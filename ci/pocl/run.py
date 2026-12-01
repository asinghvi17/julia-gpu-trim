#!/usr/bin/env python3
"""Serial CPU-only lane, shared by local validation and Actions. No shell evaluation."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

REPO = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
JULIA = ["julia", "+1.13", "--startup-file=no"]
SUMMARY = re.compile(r"Trim verify finished with (\d+) errors?, (\d+) warnings?")


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("phase", choices=["setup", "jit", "compiler", "sealed", "trim", "aot"])
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--record-baseline", action="store_true",
                        help="maintainer only: replace baseline from measured trim results")
    args = parser.parse_args()
    root = args.root.resolve()
    result = root / "results"
    result.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env.update(JULIA_PKG_PRECOMPILE_AUTO="0", CUDA_VISIBLE_DEVICES="",
               POCL_MAX_PTHREAD_COUNT="2", JULIA_NUM_THREADS="2",
               POCL_CACHE_DIR=str(root / "pocl-cache"))
    (root / "pocl-cache").mkdir(parents=True, exist_ok=True)
    env.setdefault("JULIA_NUM_PRECOMPILE_TASKS", "1")
    records = []

    def run(label, command, *, cwd=REPO, trim=False):
        log = result / (label + ".log")
        start = time.monotonic()
        print(f"START {label}", flush=True)
        with log.open("w") as stream:
            proc = subprocess.run(command, cwd=cwd, env=env, stdout=stream,
                                  stderr=subprocess.STDOUT, check=False)
        elapsed = round(time.monotonic() - start, 2)
        record = dict(name=label, exit=proc.returncode, seconds=elapsed)
        if trim:
            matches = SUMMARY.findall(log.read_text(errors="replace"))
            if matches:
                errors, warnings = map(int, matches[-1])
                if proc.returncode not in (0, 1) or (proc.returncode == 1 and errors == 0):
                    raise RuntimeError(f"{label}: unexpected compiler exit {proc.returncode}; see {log}")
            elif proc.returncode == 0 and (Path(cwd) / label).is_file():
                errors = warnings = 0
            else:
                raise RuntimeError(f"{label}: no verifier result or executable; see {log}")
            record.update(errors=errors, warnings=warnings)
        elif proc.returncode:
            print(log.read_text(errors="replace")[-12000:], flush=True)
            raise RuntimeError(f"{label}: exit {proc.returncode}")
        records.append(record)
        (result / (args.phase + ".json")).write_text(json.dumps(records, indent=2) + "\n")
        print(f"END {label} {json.dumps(record)}", flush=True)
        return record

    def julia(label, project, script):
        extra = ["--cache-only"] if label == "cache-miss" else []
        return run(label, JULIA + ["--project=" + str(root / project), str(REPO / script)] + extra)

    if args.phase == "setup":
        run("apply-cut", JULIA + [str(REPO / "tools/setup.jl"), str(root)])
        run("add-pocl", JULIA + [str(HERE / "setup.jl"), str(root)])
    elif args.phase == "jit":
        julia("ka-opencl-kernels", "jit-env", "ci/pocl/test-kernels.jl")
        julia("lifecycle-jit", "jit-env", "tools/lifecycle.jl")
        # Also run the exact KA trim input untrimmed, to distinguish input bugs.
        julia("pocl-probe-jit", "jit-env", "ci/pocl/pocl-probe.jl")
    elif args.phase == "compiler":
        julia("gpucompiler-upstream", "jit-env", "ci/pocl/test-compiler.jl")
    elif args.phase == "sealed":
        for label, script in [("lifecycle-sealed", "tools/lifecycle.jl"),
                              ("test-cache", "app/test-cache.jl"),
                              ("test-ka-cache", "app/test-ka-cache.jl"),
                              ("test-memo", "tools/test-memo.jl"),
                              ("release-failure", "app/p2-release-failure.jl"),
                              ("cache-miss", "ci/pocl/cache-miss-probe.jl")]:
            julia(label, "environment", script)
    elif args.phase == "aot":
        # Independent sources/preferences: the original CPU() probe and its
        # 445/4 ratchet continue using exactly the original CUT environment.
        env["JULIA_NUM_PRECOMPILE_TASKS"] = "1"
        aot = root / "aot"
        run("pocl-aot-setup", JULIA + [str(REPO / "app/pocl-aot/setup.jl"), str(aot)])
        for name, mode in [("test-jit", "jit-env"), ("test-registry", "environment"),
                           ("test-contexts", "environment"), ("main", "environment")]:
            run("pocl-aot-" + name, JULIA + ["--project=" + str(aot / mode),
                str(REPO / "app/pocl-aot" / (name + ".jl"))])
        try:
            run("pocl-aot-build", ["python3", str(REPO / "app/pocl-aot/build.py"),
                                   "--root", str(aot)])
        finally:
            for path in (aot / "results").glob("*"):
                shutil.copyfile(path, result / ("aot-" + path.name))
    elif args.phase == "trim":
        # Exactly one juliac at a time, each under timeout 40m, with serial precompile.
        env["JULIA_NUM_PRECOMPILE_TASKS"] = "1"
        env["JULIA_NUM_THREADS"] = "1"
        baseline = None if args.record_baseline else json.loads((HERE / "baseline.json").read_text())
        metrics = {}
        for label, script in [("release-failure", "app/p2-release-failure-local.jl"),
                              ("cache-miss", "ci/pocl/cache-miss-probe.jl"),
                              ("ka-pocl", "ci/pocl/pocl-probe.jl")]:
            build = root / "build" / label
            build.mkdir(parents=True, exist_ok=True)
            project = str(root / "environment")
            command = ["timeout", "40m"] + JULIA + ["--project=" + project,
                       "-e", "using JuliaC; JuliaC.main(ARGS)", "--",
                       "--output-exe", label, "--experimental", "--trim=safe",
                       "--project", project, str(REPO / script)]
            try:
                record = run(label, command, cwd=build, trim=True)
                metrics[label] = {k: record[k] for k in ("errors", "warnings")}
                if label != "ka-pocl" and metrics[label] != dict(errors=0, warnings=0):
                    raise RuntimeError(f"{label} must remain 0/0")
                if baseline is not None:
                    for key in ("errors", "warnings"):
                        if metrics[label][key] > baseline["probes"][label][key]:
                            raise RuntimeError(f"{label}: {key} regressed against baseline")
                if record["exit"] == 0:
                    extra = ["--cache-only"] if label == "cache-miss" else []
                    run(label + "-binary", [str(build / label)] + extra, cwd=build)
            finally:
                # Keep scratch bounded, including after an expected failed trim build.
                shutil.rmtree(build)
        if args.record_baseline:
            (HERE / "baseline.json").write_text(json.dumps(dict(
                julia="1.13.3", julia_c="0.3.12", mode="runtime_codegen=false",
                architecture="x86_64-linux-gnu", probes=metrics), indent=2) + "\n")


if __name__ == "__main__":
    main()
