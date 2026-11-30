"""Run each binary and treat finalizer diagnostics as failures, even with exit 0."""
import pathlib
import os
import subprocess
import sys

args = sys.argv[1:]
environment = dict(os.environ)
if args and args[0] == "--empty-depot":
    args.pop(0)
    # Native executable only. No task-local depot, package install, or registry.
    environment["JULIA_DEPOT_PATH"] = ""
for binary in args:
    result = subprocess.run([str(pathlib.Path(binary).resolve())], env=environment,
                            capture_output=True, text=True)
    ok = result.returncode == 0 and not result.stderr.strip()
    print(f"{pathlib.Path(binary).name}: exit={result.returncode} stderr_bytes={len(result.stderr)} {'PASS' if ok else 'FAIL'}")
    if not ok:
        print(result.stderr[:4000], file=sys.stderr)
        sys.exit(1)
