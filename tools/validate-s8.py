#!/usr/bin/env python3
"""Serial CUDA bundle validation. Removes each measured bundle after both GPU runs."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

root = Path(__file__).resolve().parent.parent
os.chdir(root)
results = []
programs = sys.argv[1:] or [f"p2-{p}" for p in
                           ("aot", "ka", "broadcast", "all", "errors", "release-failure")]


def run(args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


for program in programs:
    # Use MemFree, a stricter guard than MemAvailable, to share the box conservatively.
    while True:
        memory = dict(line.split(":", 1) for line in Path("/proc/meminfo").read_text().splitlines())
        free = int(memory["MemFree"].split()[0]) * 1024
        if free >= 6 * 1024**3:
            break
        print(f"{program}: waiting for 6 GiB free memory (free={free})", flush=True)
        time.sleep(30)
    label = "s8-" + program
    bundle = root / "outputs" / label
    if bundle.exists():
        raise RuntimeError(f"Refusing to overwrite {bundle}; measure/delete it first")
    print(f"{program}: building, free_bytes={free}", flush=True)
    run(["bash", "app/build-bundle.sh", program, label],
        env={**os.environ, "BUNDLE_ARTIFACTS": "none"})
    summary = (root / "logs" / f"{label}.result").read_text().strip()
    counts = re.fullmatch(r"exit=(\d+) errors=(\d+) warnings=(\d+) seconds=(\d+)", summary)
    if counts is None or counts.groups()[:3] != ("0", "0", "0"):
        raise RuntimeError(summary)
    for phase in ("unstripped", "stripped"):
        if phase == "stripped":
            for path in sorted(bundle.rglob("*")):
                if path.is_file() and not path.is_symlink():
                    with path.open("rb") as f:
                        elf = f.read(4) == b"\x7fELF"
                    if elf:
                        run(["strip", "--strip-debug", str(path)])
        run(["python3", "tools/s8-measure.py", str(bundle),
             f"docs/s8/{program}-{phase}.json"])
    record = {"program": program, "build": summary, "free_bytes_before_build": free, "runs": []}
    for gpu in (0, 1):
        print(f"{program}: GPU {gpu}", flush=True)
        result = run(["bash", "app/run-gpu.sh", str(bundle / "bin" / f"{program}-bundled")],
                     env={**os.environ, "CUDA_VISIBLE_DEVICES": str(gpu)},
                     capture_output=True, text=True)
        record["runs"].append({"gpu": gpu, "exit": result.returncode,
                               "stdout": result.stdout, "stderr": result.stderr})
    results.append(record)
    Path("docs/s8/validation.json").write_text(json.dumps(results, indent=2) + "\n")
    run(["rm", "-r", str(bundle)])
    print(f"{program}: PASS (bundle removed)", flush=True)
