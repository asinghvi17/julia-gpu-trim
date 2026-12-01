# Julia GPU trim experiments

CUT-01..06 let ordinary CUDA.jl/CUDACore and KernelAbstractions programs build with
Julia 1.13's `juliac --experimental --trim=safe`. Kernels are compiled ahead of time,
registered as cubins while building the image, and selected from a sealed cache at
runtime. Array types and cleanup actions are enrolled too. This is a working local
patch set against specific releases, not an upstream feature or general kernel coverage.

## Validation status

| Profile | Julia | Safe trim errors / warnings | Execution |
| --- | --- | --- | --- |
| CUDA / CUT | 1.13.3 | 0 / 0, 6 programs | 12 / 12 GPU runs on two RTX A5000s |
| DiffEqGPU Lotka–Volterra | 1.13.3 | 0 / 0 | Both GPUs pass: adaptive byte-identical; fixed max absolute error 2.7e-4 (0.0002729) |
| AMDGPU gfx1200 | 1.13.4 | 0 / 0, 5 programs plus a lifecycle probe | All pass with artifact HIP, including native empty-depot checks |
| POCL CPU CI lane | 1.13 | Green compatibility and regression lane | Existing trim baseline remains 445 errors / 4 warnings |
| OpenCL / POCL AOT phase 1 | 1.13.3 | 0 / 0, embedded SPIR-V KA saxpy | POCL CPU: 513 results correct, three typed misses, no Julia kernel compilation |

These GPU results are supplied validation provenance; repository assembly ran no GPU
tests. See the [AMDGPU report](docs/amdgpu/REPORT.md),
[shared/backend factoring](docs/amdgpu/FACTORING.md), and
[DiffEqGPU report](docs/diffeqgpu/REPORT.md). The POCL lane is green against its
recorded baseline; its standalone KA `CPU()` probe is separate from the new
OpenCL AOT application.

The CUDA validation context reports two RTX A5000s:

| Program | Trim errors / warnings | GPU runs |
| --- | --- | --- |
| `p2-aot` (CUDA vector add) | 0 / 0 | 2 / 2 |
| `p2-ka` (KA saxpy) | 0 / 0 | 2 / 2 |
| `p2-broadcast` (GPUArrays) | 0 / 0 | 2 / 2 |
| `p2-all` (combined + lifecycle) | 0 / 0 | 2 / 2 |
| `p2-errors` (cache miss + launch diagnosis) | 0 / 0 | 2 / 2 |
| `p2-release-failure` (cleanup failure) | 0 / 0 | 2 / 2 |
| **Total: 6 programs** | **0 / 0** | **12 / 12** |

The archive's [REPORT](docs/REPORT.md) and [CUTDOWN log](docs/CUTDOWN.md) describe the
earlier CPU-only work and still identify GPU checks as pending at that time. The GPU
result above is supplied task provenance; this repository assembly used no GPU. The
new [POCL local results](ci/pocl/LOCAL-RUN.md) independently exercise the CPU backends,
upstream compiler tests, sealed mocks and trim probes. POCL's current trim baseline is
**445 errors / 4 warnings**, not a trim-safe standalone `CPU()` runtime. The separate
[OpenCL AOT phase-1 report](docs/POCL-AOT-report.md) measures an embedded SPIR-V
saxpy at **0/0**, using the OpenCL.jl backend on a POCL CPU.

## Reproduce

Use the default shared Julia depot and `julia +1.13` from PATH. The source environment
under `environment/` is a template with relative path dependencies; initialize it first:

```sh
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
julia +1.13 --startup-file=no tools/setup.jl "$PWD/work"
export PROJECT="$PWD/work/environment"
export BUILD_ROOT="$PWD/work/build"
export LOG_ROOT="$PWD/work/logs"
bash app/build.sh p2-all-local
```

For the complete CPU lane, use a **new** work directory, then execute the six phases:

```sh
python3 ci/pocl/run.py setup --root work-pocl
python3 ci/pocl/run.py jit --root work-pocl
python3 ci/pocl/run.py compiler --root work-pocl
python3 ci/pocl/run.py sealed --root work-pocl
python3 ci/pocl/run.py trim --root work-pocl
python3 ci/pocl/run.py aot --root work-pocl
```

Each trim build is serial and wrapped in `timeout 40m`. Counts and timings are written
to the work directory's `results/*.json`; generated build directories are removed after
each probe. The checked-in baseline permits existing POCL verifier failures and rejects
increases in either count. Compiler crashes, timeouts, missing results and failing runnable
probes fail independently. See [reproduction details](docs/REPRODUCE.md) and
[coverage and the POCL AOT proposal](ci/pocl/COVERAGE.md).

## Patches

Apply these in order; `tools/setup.jl` installs the releases, checks their source tree
hashes, copies them into the work directory, then applies each patch with `git apply`.
All source snapshot commits use the caller's configured Git identity.

| Patch | Release | Rationale |
| --- | --- | --- |
| [CUT-01](patches/cuda/CUT-01-GPUCompiler-codegen-policy.patch) | GPUCompiler 2.25.0 | Add the compile-time `runtime_codegen` preference and skip compiler initialization when sealed. |
| [CUT-02](patches/cuda/CUT-02-GPUArrays-typed-finalizer.patch) | GPUArrays 12.3.0 | Allow typed finalizers while preserving the default JIT `DataRef{D,Any}` layout. |
| [CUT-03](patches/cuda/CUT-03-GPUToolbox-memo-static-wait.patch) | GPUToolbox 3.7.0 | Make memoization misses and opt-in C worker synchronization inferable. |
| [CUT-04](patches/cuda/CUT-04-CUDACore-sealed-runtime.patch) | CUDACore 6.5.1 | Register cubins, use a finite cleanup dispatcher, and preserve context and error details. |
| [CUT-05](patches/cuda/CUT-05-CUDA_Driver_jll-system-policy.patch) | CUDA_Driver_jll 13.5.0+1 | Support a system-driver-only sealed image without the compatibility library directory. |
| [CUT-06](patches/cuda/CUT-06-KernelAbstractions-finite-launch.patch) | KernelAbstractions 0.10.9 | Retain finite concrete launch modes when runtime codegen is disabled. |

[STATS.json](patches/cuda/STATS.json) records 605 inserted / 167 deleted lines.
[AMDGPU patches](patches/amdgpu/README.md) share CUT-01,02,03,06 and add AMD-04/05.
[OpenCL patches](patches/opencl/README.md) also share CUT-01,02,03,06 and add
SPIR-V enrollment plus the POCL host and native loader changes.
[DiffEqGPU patches](patches/diffeqgpu/README.md) layer DEQ-01..09 on CUT-01..06.
Applications, captures and small results live in `amd/` and `diffeqgpu/`;
reproduction guides are in [docs/amdgpu](docs/amdgpu/REPRODUCE.md) and
[docs/diffeqgpu](docs/diffeqgpu/REPRODUCE.md).

The sm_86 cubins and metadata in `app/` are the supplied fixtures, checked by
`app/SHA256SUMS`. Changing kernels, signatures, target architecture or compiler pins
requires recapture and revalidation. Default JIT mode remains `runtime_codegen=true`;
the sealed preference is scoped to the generated sealed environment.

The optional [S8 patches](patches/S8-README.md) remove toolkit loading from sealed
CUDACore and add an explicit artifact-free bundle mode. See the
[S8 measurements and GPU/JIT validation](docs/S8-report.md). Set up with
`tools/setup.jl <root> --s8`; CUT-only setup remains the default.
