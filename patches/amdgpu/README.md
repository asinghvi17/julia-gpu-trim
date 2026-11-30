# AMDGPU trim-safe patch set

For Julia 1.13.4 and AMDGPU 2.13.1 on gfx1200, apply patches/cuda/CUT-01,02,03,06 + AMD-04,05.
Apply each package's patches in numeric order. AMD-04 adds sealed hsaco registration
and typed runtime paths; AMD-05 fixes the HIP provider at build time.

AMD-01/02/03/06 from the supplied AMD archive were verified with `cmp` as
byte-identical to CUT-01/02/03/06 and are not duplicated here. Their package
versions are GPUCompiler 2.25.0, GPUArrays 12.3.0, GPUToolbox 3.7.0 and
KernelAbstractions 0.10.9. The original STATS.json describes the full six-patch
validated set, including the four shared patches under their historical AMD names.

The five programs and additional lifecycle probe build at 0 errors / 0 warnings
and pass on gfx1200 with artifact HIP. System HIP computes correct results but
emits shutdown diagnostics; see the [report](../../docs/amdgpu/REPORT.md).
[Reproduction](../../docs/amdgpu/REPRODUCE.md) uses `amd/app/setup.jl`,
which selects the shared CUT files directly.
