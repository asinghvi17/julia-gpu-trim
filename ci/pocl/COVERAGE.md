# What the CPU lane proves

All steps use the CUT-patched releases. `tools/setup.jl` checks the installed source
tree against Pkg's release tree hash before copying it and applying patches. No GPU
is needed; CUDA visibility is empty throughout the runner. OpenCL operations explicitly
select the POCL CPU device rather than the host's default OpenCL platform.

| Area | Exercised here | Requires a CUDA box |
| --- | --- | --- |
| GPUCompiler default mode | Real Julia inference, method overlays, LLVM optimization, native code generation/reflection, compile hooks and caches; upstream SPIR-V tests through both Khronos and LLVM backends, including validation tools | PTX device behavior and CUDA backend integration on real hardware |
| KA | KA 0.10.9 `CPU()` / `POCLBackend`, argument adaptation, partial workgroups (513 elements), Float32/Float64/Int, saxpy, workgroup reduction, `@localmem` and `@synchronize` | `CUDABackend` sealed launch with actual device arguments and streams |
| OpenCL + GPUArrays | OpenCL.jl 1.0.0 on `pocl_jll`, `CLArray` kernel launches and GPUArrays broadcast for all three element types | CUDA allocations, device copies and broadcast cubin execution |
| GPUArrays lifetime | Default JIT reference layout and mocked callback reference counting, including concurrent last-lease behavior | Driver-backed allocation release under load |
| GPUToolbox | Upstream memoization/LazyInitialized concurrency and separate-process serialization tests | Driver-dependent users of these helpers |
| CUDACore sealed mode | Mock lifecycle and handle caches, enrollment checks, ELF/entry/SM registration checks, exact KA signatures/options, typed `AOTCacheMiss`, single cleanup-failure report and retained resource | Loading registered cubins, module/stream/event resources, context switching, launch diagnosis, pools, periodic draining of actual GPU resources |
| Trim | Real `--trim=safe` verifier counts; executable cleanup-failure and cache-only error probes | Running the other CUDA binaries and validating both physical GPUs |

KA 0.10.9's CPU backend uses its own `pocl_standalone_jll` bindings. OpenCL.jl uses
`pocl_jll` via the ICD loader. Both are tested: the ordinary CPU `Array` KA suite and
the OpenCL `CLArray` suite exercise distinct host integrations of the shared SPIR-V
compiler. CPU Array broadcast is Base broadcast; the CLArray suite is what covers
GPUArrays broadcast compilation.

`test-compiler.jl` runs 13 explicitly named upstream native testsets and 12 SPIR-V
testsets for each of `:khronos` and `:llvm` (137 assertions total). Bodies are evaluated
verbatim from the patched release with original source locations; the selector asserts
every label exists exactly once. It excludes upstream CUDA/AMDGPU/Metal suites,
precompile subprocess stress, the large atomics matrix, and native cases that depend on
PTX helpers. This is a deliberately bounded test subset, not GPUCompiler's entire suite.

The trimmed error probe retains the complete original `p2-errors` compilation graph,
but `--cache-only` exits immediately after the unsupported-option `AOTCacheMiss` and
empty module-cache checks. It does not allocate a CuArray. The CUDA-only local probes
retain the archive's four unused JLL initializer stubs and local artifact bootstrap.
The POCL trim probe has **no stubs**: its real POCL initialization and runtime compiler
remain visible to the verifier.

## Reading the metric

`baseline.json` was measured on Julia 1.13.3 / JuliaC 0.3.12, Linux x86_64, with
`runtime_codegen=false`: cleanup failure 0/0, cache miss 0/0, KA POCL 445/4.
The KA probe runs successfully untrimmed in default JIT mode. Its trimmed build fails
verification, so no POCL binary is run. The lane compares errors and warnings separately;
an improvement in one cannot hide a regression in the other. It never updates the
baseline automatically. Infrastructure failures and executable test failures are errors
even when a verifier count would fit the baseline. Updating Julia's 1.13 patch version
or dependency pins may require reviewing and remeasuring this baseline.

The 445 errors include dynamic library setup, device-query wrappers, compiler/reflection
and printing paths; examples include unresolved `dlopen`, `clGetDeviceInfo`, `sizeof`
and `show_unquoted` calls. This is broader than a single missing kernel cache. Counts
track the reachable program, not unique root causes or a prediction of patch size.

## POCL AOT path

Phase 1 is implemented separately for **OpenCL.jl's OpenCLBackend**, with an
embedded SPIR-V image and a measured 0/0 saxpy executable on POCL CPUs.
`python3 ci/pocl/run.py aot --root <new-root>` applies its isolated patch set,
runs JIT/registry/context/error tests, builds and runs the sealed executable.
See [design](../../docs/POCL-AOT-design.md) and
[report](../../docs/POCL-AOT-report.md). This does not change the standalone
KA `CPU()` probe or its 445/4 baseline. The original proposal below also covers
future standalone-backend work and remains broader than phase 1.

At build time, compile each enrolled `(kernel type, argument tuple, canonical launch
options, target capabilities)` into SPIR-V with GPUCompiler. Register the bytes, entry
name, ABI/version checks and required extensions in immutable image data, much like
CUDACore's cubin registration. Keep context/program/kernel handles out of serialization.
In sealed mode, dispatch only to registered images and throw a typed cache miss before
device access for unsupported signatures. Default JIT mode should retain its existing
compiler and cache behavior.

At runtime, create a POCL CPU context, feed registered IL to `clCreateProgramWithIL`,
build/link it for that device, and cache the resulting program/kernel with typed lifetime
management. POCL may still lower SPIR-V to CPU machine code; the goal is to remove
runtime **Julia/GPUCompiler** compilation from the sealed image. KA's standalone
host-kernel extension also needs a finite typed launch wrapper, argument/lifetime
handling, and explicit compatibility checks for that extension's ABI. Share enrollment
and image validation with OpenCL.jl where feasible.

Reaching 0/0 also requires trimming the dynamic loader, device capability queries and
error/reporting paths reached by initialization and launch. Preserve real initialization
and cleanup failure behavior; disabling required POCL initializers is not a solution.
Validate one Float32 saxpy at 0/0 and run it first, then add workgroup/shared memory,
Float64/Int, broadcast, cache misses and cleanup failure tests.

Engineering estimate: about **400–800 implementation lines plus 200–400 test/docs
lines**, roughly **1–2 engineer-weeks** for a minimal shared cache and one sealed CPU
launch path, excluding upstream review and multi-platform hardening. Simple fixture
SPIR-V images should be a few to tens of KiB each; measure actual executable/artifact
size after excluding the reachable Julia compiler. These are planning estimates, not
measured savings or a guarantee that cache registration alone produces 0/0.

Upstream references: [KA 0.10 backend changes](https://juliagpu.github.io/KernelAbstractions.jl/),
[OpenCL CPU runtime setup](https://github.com/JuliaGPU/OpenCL.jl),
[GPUCompiler](https://github.com/JuliaGPU/GPUCompiler.jl).
