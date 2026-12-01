#!/usr/bin/env python3
"""Inventory a transient bundle without retaining its payload. No third-party modules."""
import json
import os
from pathlib import Path
import subprocess
import sys

bundle = Path(sys.argv[1])


def allocated(path):
    return int(subprocess.check_output(["du", "-B1", "-s", str(path)], text=True).split()[0])


files = {}
for root, _, names in os.walk(bundle):
    for name in names:
        path = Path(root) / name
        if not path.is_symlink():
            files[str(path.relative_to(bundle))] = path.stat().st_size
artifacts = bundle / "share/julia/artifacts"
report = {
    "allocated_bytes": allocated(bundle),
    "regular_file_bytes": sum(files.values()),
    "sections_allocated_bytes": {p.name: allocated(p) for p in sorted(bundle.iterdir())},
    "artifacts_allocated_bytes": {p.name: allocated(p) for p in sorted(artifacts.iterdir())}
    if artifacts.exists() else {},
    "files": files,
}
with open(sys.argv[2], "w", encoding="utf-8") as out:
    json.dump(report, out, indent=2, sort_keys=True)
    out.write("\n")
print(json.dumps({k: v for k, v in report.items() if k != "files"}, sort_keys=True))
