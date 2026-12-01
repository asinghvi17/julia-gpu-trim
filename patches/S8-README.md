# S8: driver-only sealed CUDA bundles

Apply CUT-01..06 first, then the S8 patches to their named packages. A fresh setup is:

```sh
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
julia +1.13 --startup-file=no tools/setup.jl "$PWD/work-s8" --s8
export PROJECT="$PWD/work-s8/environment"
python3 tools/validate-s8.py
```

The validation script requires `strip` (GNU binutils), builds serially, waits for 6 GiB
free memory, measures each bundle before and after removing ELF debug sections, runs
both GPUs, and deletes each bundle. It writes small inventories under `docs/s8/`.

* **S8-01 / CUDACore 6.5.1:** `GPUCompiler.RUNTIME_CODEGEN` gates toolkit imports,
  toolkit initialization/compatibility checks and the compiler precompile workload.
  `local_toolkit`/`local_compiler` are always defined from the same preference namespace
  priority as the JLLs. Provider bindings remain defined as `nothing` when codegen is
  disabled; compiler/reflection tooling is unavailable in that mode.
  The sealed array/launch path calls the driver API. It needs no `libcudart`;
  its only host use was version querying. `runtime_version()` and `compiler_version()`
  explicitly diagnose the missing toolkit in sealed mode; `driver_version()` continues
  to report the host driver API. Preference setters use UUIDs so they still work without
  loading the JLL modules. JIT mode retains the original toolkit path.
* **S8-02 / CUDA_Driver_jll 13.5.0+1:** the existing explicit `compat=false` preference
  (including the string `"false"`) selects no artifact/wrapper. The package still defines
  `libcuda` as the system library name and records its compile-time preference. This also
  stops the artifact selector from downloading/copying the compatibility-driver payload.
  The JIT twin with `compat=false` also loses `cuda_inspect_driver`; this is harmless
  because `inspect_driver` checks `@isdefined` before using that helper.
* **S8-03 / JuliaC 0.3.12:** add the explicit generic `--bundle-no-artifacts` option.
  JuliaC/PackageCompiler bundle the *whole manifest*, including build-only dependencies,
  rather than the modules or libraries surviving trim. Package-side conditional imports
  cannot change that behavior. This option skips artifact collection/copying, preserves
  the normal Julia/stdlib libraries and certificates, and leaves the default unchanged.
  It conflicts with `--bundle-lazy-artifacts` and requires `--bundle`.

For these six sealed CUDA applications, use:

```sh
BUNDLE_ARTIFACTS=none bash app/build-bundle.sh p2-all s8-example
```

This passes `--bundle-no-artifacts`; omitting the environment setting retains the old
bundle behavior. The application bootstrap stubs ten unused compiler/PoCL JLL
initializers (the original four plus LLVMExtra, LMDB, SLEEF, SPIRV backend/tools and
libpciaccess), plus LLVM's build-only initializer so it cannot request the disabled
LLVMExtra library at executable startup. Their lazy libraries still resolve artifact
paths in `__init__` otherwise.
CUDA runtime/compiler/backend JLLs are omitted by the package patch, not stubbed.
The driver initializer is not stubbed. No runtime library needed by these tests is removed.

The six CUDACore-only launchers support artifact-free deployment. Ordinary sealed
`using cuBLAS` and `using CUDA` are separately validated against the shared depot, with
their JLL dependencies present. The CUDA umbrella also loads CUDATools and its compiler
JLL; `runtime_codegen=false` disables compilation, not all downstream toolkit imports.
This does not establish a trimmed cuBLAS/CUDA application bundle: simply copying cuBLAS
runtime libraries is insufficient to guarantee that JLL initializers, artifact lookup,
other CUDA imports and host call paths survive trimming and deployment. Such bundles
need their own artifact selection, initialization audit and trim/run validation; do not
use this application's `--bundle-no-artifacts` recipe for them. Ordinary Julia loads
still need build-time compiler dependencies for generated host functions. This work
does not make a fresh Pkg installation artifact-free.

See [the measured report](../docs/S8-report.md) for versions, exact commands, sizes and
GPU/JIT results. CUT-only setup remains available without `--s8`.
