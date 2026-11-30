#!/usr/bin/env python3
"""Export the CUT-NN patches from the per-package source repositories and write STATS.json.

usage: export-patches.py <src-root> <out-dir> [<final-patch-dir>]

<src-root>/<pkg> are git repositories with a `pristine` tag (the released package source);
the working tree holds the cut-down version. Each patch starts with a one-line rationale,
followed by `git diff pristine` without index lines, in the same format as the FINAL patches.
STATS.json lists added/deleted lines per patch; with <final-patch-dir>, the FINAL patches are
measured the same way as "before".
"""
import json, os, re, subprocess, sys

PATCHES = [
    # (number, package, topic, rationale)
    ("01", "GPUCompiler", "codegen-policy",
     "Honor the compile-time no-codegen policy without initializing the runtime compiler or REPL."),
    ("02", "GPUArrays", "typed-finalizer",
     "Let `DataRef` optionally carry a typed finalizer, keeping the untyped layout as the default."),
    ("03", "GPUToolbox", "memo-static-wait",
     "Use one indexed miss closure and an opt-in typed C worker adapter for sealed synchronization."),
    ("04", "CUDACore", "sealed-runtime",
     "Serve enrolled cubins through ordinary CUDA APIs, with one finite dispatcher for asynchronous cleanup, context restoration and real errors."),
    ("05", "CUDA_Driver_jll", "system-policy",
     "Let a sealed image select the system driver (`compat = false` or \"false\") without exposing the compat directory."),
    ("06", "KernelAbstractions", "finite-launch",
     "Retain finite concrete launch modes only when runtime codegen is disabled."),
]

def count(patch_text):
    added = deleted = 0
    for line in patch_text.splitlines():
        if line.startswith("+++ ") or line.startswith("--- "):
            continue
        if line.startswith("+"):
            added += 1
        elif line.startswith("-"):
            deleted += 1
    return added, deleted

def main():
    src_root, out_dir = sys.argv[1], sys.argv[2]
    final_dir = sys.argv[3] if len(sys.argv) > 3 else None
    os.makedirs(out_dir, exist_ok=True)
    stats = []
    for number, pkg, topic, rationale in PATCHES:
        repo = os.path.join(src_root, pkg)
        diff = subprocess.run(["git", "-C", repo, "diff", "pristine", "--no-color", "--no-ext-diff"],
                              check=True, capture_output=True, text=True).stdout
        # same header format as the FINAL patches: no `diff --git`/`index` lines
        diff = "\n".join(l for l in diff.splitlines()
                         if not (l.startswith("diff --git") or l.startswith("index ")
                                 or l.startswith("new file mode") or l.startswith("deleted file mode"))) + "\n"
        # strip the function context after hunk headers, as FINAL did
        diff = re.sub(r"^(@@ [^@]* @@).*$", r"\1", diff, flags=re.M)
        name = f"CUT-{number}-{pkg}-{topic}.patch"
        with open(os.path.join(out_dir, name), "w") as f:
            f.write(f"Rationale: {rationale}\n\n{diff}")
        added, deleted = count(diff)
        entry = {"patch": name, "package": pkg, "added": added, "deleted": deleted,
                 "changed": added + deleted}
        if final_dir:
            final = [p for p in os.listdir(final_dir) if p.startswith(f"FINAL-{number}-")]
            if final:
                fa, fd = count(open(os.path.join(final_dir, final[0])).read())
                entry["before"] = {"patch": final[0], "added": fa, "deleted": fd, "changed": fa + fd}
        stats.append(entry)
        print(f"{name}: +{added} -{deleted}" + (f"  (before +{entry['before']['added']} -{entry['before']['deleted']})" if "before" in entry else ""))
    total = {"added": sum(s["added"] for s in stats), "deleted": sum(s["deleted"] for s in stats)}
    total["changed"] = total["added"] + total["deleted"]
    if final_dir:
        total["before"] = {"added": sum(s["before"]["added"] for s in stats if "before" in s),
                           "deleted": sum(s["before"]["deleted"] for s in stats if "before" in s)}
        total["before"]["changed"] = total["before"]["added"] + total["before"]["deleted"]
    with open(os.path.join(out_dir, "STATS.json"), "w") as f:
        json.dump({"patches": stats, "total": total}, f, indent=2)
        f.write("\n")
    print("total:", total)

if __name__ == "__main__":
    main()
