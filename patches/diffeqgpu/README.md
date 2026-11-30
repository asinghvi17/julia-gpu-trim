# DiffEqGPU Lotka–Volterra trim-safe patches

Use Julia 1.13.3, DiffEqGPU 3.21.6 and the pinned CUDA releases from CUT.
Apply CUT-01..06 from `../cuda/` first, then DEQ-01..09 in numeric order.
DEQ-08 targets CUDACore 6.5.1 after CUT-04; all other DEQ patches target DiffEqGPU.

| Patch | Purpose |
| --- | --- |
| DEQ-01 | KernelAbstractions compatibility |
| DEQ-02 | CUDACore extension |
| DEQ-03 | Specialize solve keywords |
| DEQ-04 | Propagate ensemble settings |
| DEQ-05 | Specialize RNG forwarding |
| DEQ-06 | Unbox tstops |
| DEQ-07 | Static isbits problem fields |
| DEQ-08 | CUDACore bitstype validation |
| DEQ-09 | Finite save-mode launch |

`LV-CUT-01-registration.patch` records the +11/-14 application adaptation from
the earlier registration API. It is already applied to `../../diffeqgpu/app/`
and its signature-check fixture; do not apply it again. STATS.json is the
CUT revalidation record: no package patch changed or required rebasing.
The package_patches field preserves the earlier per-patch counts and rationales.
The DEQ package patches come unchanged from the earlier validated archive.

The stock safe build reports 0 errors / 0 warnings. Adaptive CSVs are byte-identical
on both RTX A5000s; fixed runs have maximum absolute error 0.0002729.
See [report](../../docs/diffeqgpu/REPORT.md) and
[reproduction](../../docs/diffeqgpu/REPRODUCE.md).
