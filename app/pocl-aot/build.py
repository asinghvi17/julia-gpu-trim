#!/usr/bin/env python3
"""One serial safe-trim build; retain verifier metrics even on expected failure."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import time

HERE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--label", default="pocl-aot")
    parser.add_argument("--memory-wait-seconds", type=int, default=300,
                        help="maximum time to wait for 6 GiB available memory (default: 300)")
    args = parser.parse_args()
    if args.memory_wait_seconds < 0:
        parser.error("--memory-wait-seconds must be nonnegative")
    root = args.root.resolve()
    project = root / "environment"
    build = root / "build" / args.label
    result = root / "results"
    build.mkdir(parents=True, exist_ok=True)
    result.mkdir(parents=True, exist_ok=True)
    cache = root / "pocl-cache"
    cache.mkdir(exist_ok=True)
    env = os.environ.copy()
    env.update(JULIA_NUM_PRECOMPILE_TASKS="1", JULIA_PKG_PRECOMPILE_AUTO="0",
               JULIA_NUM_THREADS="1", POCL_MAX_PTHREAD_COUNT="2",
               POCL_CACHE_DIR=str(cache), CUDA_VISIBLE_DEVICES="")
    # Build only with at least 6 GiB currently available (Linux lane).
    available = next(int(line.split()[1]) * 1024
                     for line in Path("/proc/meminfo").read_text().splitlines()
                     if line.startswith("MemAvailable:"))
    deadline = time.monotonic() + args.memory_wait_seconds
    while available < 6 * 1024**3:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise RuntimeError(f"Timed out waiting for 6 GiB of available memory after "
                               f"{args.memory_wait_seconds:g}s; available={available / 1024**3:.2f} GiB")
        print("Waiting for 6 GiB of available memory", flush=True)
        time.sleep(min(30, remaining))
        available = next(int(line.split()[1]) * 1024
                         for line in Path("/proc/meminfo").read_text().splitlines()
                         if line.startswith("MemAvailable:"))
    command = ["timeout", "40m", "julia", "+1.13", "--startup-file=no",
               "--project=" + str(project), "-e", "using JuliaC; JuliaC.main(ARGS)", "--",
               "--output-exe", "pocl-aot", "--experimental", "--trim=safe",
               "--project", str(project), str(HERE / "main.jl")]
    start = time.monotonic()
    log = result / (args.label + ".log")
    with log.open("w") as stream:
        proc = subprocess.run(command, cwd=build, env=env, stdout=stream,
                              stderr=subprocess.STDOUT, check=False)
    record = dict(command=command, exit=proc.returncode,
                  seconds=round(time.monotonic() - start, 2))
    matches = re.findall(r"Trim verify finished with (\d+) errors?, (\d+) warnings?",
                         log.read_text(errors="replace"))
    if matches:
        record.update(zip(("errors", "warnings"), map(int, matches[-1])))
    elif proc.returncode == 0 and (build / "pocl-aot").is_file():
        record.update(errors=0, warnings=0)
    else:
        record["infrastructure_failure"] = True
    (result / (args.label + ".json")).write_text(json.dumps(record, indent=2) + "\n")
    print(json.dumps(record), flush=True)
    if proc.returncode:
        raise SystemExit(proc.returncode)
    if record.get("errors") != 0 or record.get("warnings") != 0:
        raise RuntimeError("POCL AOT requires exactly 0 trim errors and 0 warnings")
    record["runs"] = []
    # Fixture paths are build-time inputs; neither runtime mode may read them.
    env["POCL_AOT_FIXTURES"] = str(root / "nonexistent-fixtures")
    for extra in ([], ["--cache-only"]):
        with (result / (args.label + ("-miss" if extra else "-binary") + ".log")).open("w") as stream:
            run = subprocess.run([str(build / "pocl-aot")] + extra, cwd=build, env=env,
                                 stdout=stream, stderr=subprocess.STDOUT, check=False)
        record["runs"].append(dict(args=extra, exit=run.returncode))
        (result / (args.label + ".json")).write_text(json.dumps(record, indent=2) + "\n")
        if run.returncode:
            raise RuntimeError("POCL AOT binary failed: " + str(extra))


if __name__ == "__main__":
    main()
