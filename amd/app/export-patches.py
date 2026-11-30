"""Export source diffs without requiring a Git workspace."""
import difflib
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
out = pathlib.Path(__file__).resolve().parents[2] / "patches" / "amdgpu"
src, pristine = root / "src", root / "pristine"
changes = {"runtime": [], "policy": []}
for p in sorted(set(p.relative_to(src / "AMDGPU") for p in (src / "AMDGPU").rglob("*") if p.is_file()) |
                set(p.relative_to(pristine / "AMDGPU") for p in (pristine / "AMDGPU").rglob("*") if p.is_file())):
    if p.suffix in (".orig", ".rej"):
        continue
    a, b = pristine / "AMDGPU" / p, src / "AMDGPU" / p
    if a.exists() and b.exists() and a.read_bytes() == b.read_bytes():
        continue
    before = a.read_text().splitlines(keepends=True) if a.exists() else []
    after = b.read_text().splitlines(keepends=True) if b.exists() else []
    diff = list(difflib.unified_diff(before, after,
        fromfile="a/" + str(p) if a.exists() else "/dev/null",
        tofile="b/" + str(p) if b.exists() else "/dev/null"))
    changes["policy" if str(p) == "src/libs.jl" else "runtime"].extend(diff)

for key, name, rationale in (
    ("runtime", "AMD-04-AMDGPU-sealed-runtime.patch", "Exact offline hsaco enrollment and typed runtime paths, preserving default JIT behavior."),
    ("policy", "AMD-05-AMDGPU-HIP-provider-policy.patch", "Fix the sealed HIP library at build time instead of resolving a runtime provider.")):
    (out / name).write_text("Rationale: " + rationale + "\n\n" + "".join(changes[key]))

print("Exported AMD-04 and AMD-05; historical STATS.json is unchanged.")
