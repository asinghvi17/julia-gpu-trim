#!/usr/bin/env python3
"""Apply DEQ in order to a fresh CUT root and preserve the phase-2 dependency lock."""
from pathlib import Path
import subprocess
import sys
import tomllib

root = Path(sys.argv[1])
deq = Path(__file__).resolve().parents[2]
root, deq = root.resolve(), deq.resolve()
lines = []
patches = sorted((deq / "patches" / "diffeqgpu").glob("DEQ-*.patch"))
assert len(patches) == 9, "Expected exactly DEQ-01 through DEQ-09"
for patch in patches:
    package = "CUDACore" if patch.name.startswith("DEQ-08") else "DiffEqGPU"
    command = ["git", "-C", str(root / "src" / package), "apply"]
    subprocess.run([*command, "--check", str(patch)], check=True)
    subprocess.run([*command, str(patch)], check=True)
    line = f"{patch.name}: applied cleanly (git apply --check + git apply)"
    lines.append(line)
    print(line, flush=True)
Path("diffeqgpu/logs/deq-application.txt").write_text("\n".join(lines) + "\n")
for source, target in (("environment", "environment"), ("capture-env", "capture-env")):
    dest = Path("diffeqgpu") / target
    dest.mkdir(exist_ok=True)
    original = tomllib.loads((deq / "diffeqgpu" / source / "Manifest.toml").read_text())["deps"]
    for filename in ("Project.toml", "Manifest.toml", "LocalPreferences.toml"):
        text = (deq / "diffeqgpu" / source / filename).read_text()
        text = text.replace("../src/", str(root / "src") + "/")
        (dest / filename).write_text(text)
    relocated = tomllib.loads((dest / "Manifest.toml").read_text())["deps"]
    def records(deps):
        return {name: [{k: v for k, v in record.items() if k != "path"}
                       for record in entries] for name, entries in deps.items()}
    assert records(original) == records(relocated)
    print(f"{target}: all {len(original)} phase-2 manifest dependency records preserved except paths")
