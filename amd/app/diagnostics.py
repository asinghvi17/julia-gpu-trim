"""Group a retained raw verifier log; output contains counts only."""
import collections
import pathlib
import re
import sys

for name in sys.argv[1:]:
    text = pathlib.Path(name).read_text(errors="replace")
    groups = collections.Counter()
    for error in re.split(r"(?m)^Error #\d+:", text)[1:]:
        if "/src/AMDGPU/src/AMDGPU.jl:" in error:
            group = "AMDGPU initialization, discovery and diagnostics"
        elif "@ ROCm_Runtime " in error:
            group = "ROCm artifact selection"
        elif any("@ " + n + " " in error for n in ("XML2_jll", "Libiconv_jll", "Hwloc_jll", "pocl_standalone_jll")):
            group = "Unused JLL initialization"
        elif "load_preference" in error:
            group = "Runtime memory-pool preference"
        elif "_show_default" in error:
            group = "Reflective pointer diagnostics from hostcall cleanup"
        elif "hostcall" in error:
            group = "Hostcall state and callbacks"
        elif "errormonitor" in error:
            group = "Background error rendering"
        elif "cached_lookup" in error:
            group = "JIT cache lookup"
        elif "Core.invoke_in_world" in error:
            group = "Cooperative wait world-age invocation"
        elif "unchecked_hipStreamQuery" in error:
            group = "Stream query inference cycle"
        elif "DataRef" in error:
            group = "Untyped storage finalizer"
        elif "pool_mark!" in error:
            group = "Abstract pool status reference"
        elif "alloc_or_retry!" in error:
            group = "Open reclaim hook list"
        else:
            group = "Other"
        groups[group] += 1
    print(pathlib.Path(name).stem, dict(sorted(groups.items())))
