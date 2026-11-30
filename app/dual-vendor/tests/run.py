"""Run serially; a zero exit with native diagnostics is still a failure."""
import json
import os
from pathlib import Path
import subprocess
import sys

binary, driver_shim, destination = map(Path, sys.argv[1:])
# Interposition changes dlopen's caller, hence its RUNPATH. Preserve Julia's
# native search directories while denying only the two driver names.
linked = subprocess.check_output(["ldd", str(binary.resolve())], text=True)
runtime_dirs = [str(Path(line.split("=>", 1)[1].split()[0]).parent)
                for line in linked.splitlines() if "libjulia" in line and "=>" in line]
search_path = ":".join(runtime_dirs + [os.environ.get("LD_LIBRARY_PATH", "")])
results = []
for label, overrides, expected in (
    ("gpu0", {"CUDA_VISIBLE_DEVICES": "0"}, "NVIDIA: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS"),
    ("gpu1", {"CUDA_VISIBLE_DEVICES": "1"}, "NVIDIA: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS"),
    ("cuda-hidden", {"CUDA_VISIBLE_DEVICES": ""}, "no NVIDIA device\nno AMD device"),
    ("drivers-unavailable", {"LD_PRELOAD": str(driver_shim.resolve()), "LD_LIBRARY_PATH": search_path}, "no NVIDIA device\nno AMD device"),
):
    run = subprocess.run([str(binary.resolve())], env=os.environ | overrides,
                         capture_output=True, text=True, timeout=120)
    result = dict(label=label, exit=run.returncode, stdout=run.stdout, stderr=run.stderr)
    results.append(result)
    print(json.dumps(result), flush=True)
    if run.returncode or run.stderr or expected not in run.stdout:
        destination.write_text(json.dumps(results, indent=2) + "\n")
        raise SystemExit(f"FAIL: {label}")
destination.write_text(json.dumps(results, indent=2) + "\n")
