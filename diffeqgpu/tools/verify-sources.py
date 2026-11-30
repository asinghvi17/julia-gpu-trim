#!/usr/bin/env python3
"""Reverse the supplied patches in copies and verify pristine registry tree hashes."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import sys

root = Path(sys.argv[1]).resolve()
repo = Path(__file__).resolve().parents[2]
scratch = Path(os.environ["TMPDIR"]) / "verify-pristine"
scratch.mkdir()
reference = json.loads(Path("diffeqgpu/reference/pristine-packages.json").read_text())
arguments = []
for package, entry in reference.items():
    dest = scratch / package
    shutil.copytree(root / "src" / package, dest)
    patches = []
    if package != "DiffEqGPU":
        patches.extend((repo / "patches" / "cuda").glob(f"CUT-*-{package}-*.patch"))
    if package in ("DiffEqGPU", "CUDACore"):
        patches.extend(p for p in sorted((repo / "patches" / "diffeqgpu").glob("DEQ-*.patch"))
                       if (p.name.startswith("DEQ-08")) == (package == "CUDACore"))
    for patch in reversed(patches):
        subprocess.run(["git", "-C", str(dest), "apply", "--reverse", str(patch)], check=True)
    arguments.extend((str(dest), entry["git-tree-sha1"]))
code = '''using Pkg
for i in 1:2:length(ARGS)
    @assert bytes2hex(Pkg.GitTools.tree_hash(ARGS[i])) == ARGS[i+1] ARGS[i]
    println(basename(ARGS[i]), ": pristine registry tree verified after reversing CUT/DEQ")
end
'''
result = subprocess.run(["julia", "+1.13", "--startup-file=no", "-e", code, *arguments],
                        check=True, text=True, capture_output=True)
print(result.stdout, end="")
Path("diffeqgpu/logs/pristine-sources.txt").write_text(result.stdout)
shutil.rmtree(scratch)
