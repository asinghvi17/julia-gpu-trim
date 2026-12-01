"""Serial native tests: exact stdout, zero exit, and no native stderr."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("binary", type=Path)
parser.add_argument("driver_shim", type=Path)
parser.add_argument("destination", type=Path)
parser.add_argument("--vendor", choices=("nvidia", "amd"), default="nvidia")
parser.add_argument("--hip-provider", type=Path, help="real libamdhip64.so.7 provider")
parser.add_argument("--hip-probe-dir", type=Path, help="directory of test-only fake libamdhip64.so.7")
args = parser.parse_args()
binary = str(args.binary.resolve())
# Clear inherited masks and fault injection; specify all masks for normal cases.
base = dict(os.environ)
for key in ("CUDA_VISIBLE_DEVICES", "HIP_VISIBLE_DEVICES", "ROCR_VISIBLE_DEVICES",
            "LD_PRELOAD", "DUAL_TEST_UNSUPPORTED_NVIDIA", "DUAL_TEST_UNSUPPORTED_AMD",
            "DUAL_TEST_HIP_TRACE", "DUAL_TEST_HIP_ARCH"):
    base.pop(key, None)
# Interposition changes dlopen's caller, hence its RUNPATH. Preserve Julia's
# native search directories while denying only the two driver names.
linked = subprocess.check_output(["ldd", binary], text=True)
runtime_dirs = [str(Path(line.split("=>", 1)[1].split()[0]).parent)
                for line in linked.splitlines() if "libjulia" in line and "=>" in line]
provider_dirs = [str(args.hip_provider.resolve().parent)] if args.hip_provider else []
base["LD_LIBRARY_PATH"] = ":".join(provider_dirs + runtime_dirs + [base.get("LD_LIBRARY_PATH", "")])
fallback = "no compatible NVIDIA device (requires major 8, capability >= 8.6)\n"
absent = fallback + "no compatible AMD device (requires gfx1200)\n"
nvidia_pass = "backend: NVIDIA sm_86\nNVIDIA: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS\n"
amd_pass = fallback + "backend: AMD gfx1200\nAMD: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS\n"
hidden = dict(CUDA_VISIBLE_DEVICES="-1", HIP_VISIBLE_DEVICES="-1", ROCR_VISIBLE_DEVICES="-1")
amd_visible = dict(CUDA_VISIBLE_DEVICES="", HIP_VISIBLE_DEVICES="0", ROCR_VISIBLE_DEVICES="0")
cases = []
if args.vendor == "nvidia":
    for i in (0, 1):
        cases.append((f"gpu{i}", hidden | {"CUDA_VISIBLE_DEVICES": str(i)}, nvidia_pass, None))
    cases.append(("nvidia-arch-mismatch", hidden | {
        "CUDA_VISIBLE_DEVICES": "0", "DUAL_TEST_UNSUPPORTED_NVIDIA": "1"}, absent, None))
else:
    cases.extend((
        ("amd-visible", amd_visible, amd_pass, None),
        ("amd-arch-mismatch", amd_visible | {"DUAL_TEST_UNSUPPORTED_AMD": "1"}, absent, None),
        # Deliberate inheritance test: HIP honors CUDA_VISIBLE_DEVICES when
        # HIP_VISIBLE_DEVICES is unset. ROCR is also intentionally unset here.
        ("cuda-mask-inherited-by-hip", {"CUDA_VISIBLE_DEVICES": ""}, absent, None),
    ))
cases.extend((
    ("all-hidden", hidden, absent, None),
    ("drivers-unavailable", dict(CUDA_VISIBLE_DEVICES="0", HIP_VISIBLE_DEVICES="0",
        ROCR_VISIBLE_DEVICES="0", LD_PRELOAD=str(args.driver_shim.resolve())), absent, None),
))
if args.hip_probe_dir:
    trace_dir = Path(tempfile.mkdtemp(prefix="hip-probe-", dir=args.destination.resolve().parent))
    probe_env = amd_visible | {
        "LD_LIBRARY_PATH": str(args.hip_probe_dir.resolve()) + ":" + base["LD_LIBRARY_PATH"],
        "DUAL_TEST_HIP_ARCH": "gfx1100",
    }
    if args.vendor == "nvidia":
        cases.append(("nvidia-does-not-load-hip", probe_env | {
            "CUDA_VISIBLE_DEVICES": "0", "DUAL_TEST_HIP_TRACE": str(trace_dir / "nvidia")},
            nvidia_pass, ""))
    cases.append(("hip-probe-arch-mismatch", probe_env | {
        "CUDA_VISIBLE_DEVICES": "0" if args.vendor == "nvidia" else "-1",
        "DUAL_TEST_UNSUPPORTED_NVIDIA": "1", "DUAL_TEST_HIP_TRACE": str(trace_dir / "mismatch")},
        absent, "loaded\ninit\ncount\nproperties\n"))
results = []
for label, overrides, expected, expected_trace in cases:
    run = subprocess.run([binary], env=base | overrides,
                         capture_output=True, text=True, timeout=120)
    result = dict(label=label, overrides=overrides, exit=run.returncode,
                  stdout=run.stdout, stderr=run.stderr)
    if expected_trace is not None:
        trace = Path(overrides["DUAL_TEST_HIP_TRACE"])
        result["hip_trace"] = trace.read_text() if trace.exists() else ""
    results.append(result)
    args.destination.write_text(json.dumps(results, indent=2) + "\n")
    print(json.dumps(result), flush=True)
    if (run.returncode or run.stderr or run.stdout != expected or
            (expected_trace is not None and result["hip_trace"] != expected_trace)):
        raise SystemExit(f"FAIL: {label}")
print(f"All {len(results)} native cases PASS; exact stdout and empty stderr.")
