# S8: sealed CUDA toolkit removal

Revalidated after the review fixes on 2026-11-30 on juliahub-omniverse: two NVIDIA
RTX A5000 (sm_86), driver 615.71.09 / driver API 13.4, Julia 1.13.3, Linux x86_64.
Stripping used GNU Binutils for Ubuntu 2.46.

The combined bundle is **111,386,624 bytes (106.2 MiB)** unstripped and
**76,324,864 bytes (72.8 MiB)** after optional `strip --strip-debug`, compared with
**3,065,389,056 bytes (2.855 GiB)** before S8. The stripped bundle is 97.5% smaller
than the original unstripped bundle. Stripping is separate from S8.

All six final builds have **0 trim verifier errors / 0 warnings**. **12/12 GPU runs
pass** on the two A5000s. Sealed `using CUDA` / `using cuBLAS` precompiles and loads,
and the ordinary JIT regression passes on both GPUs. Every final and diagnostic bundle
was deleted; no `--bundle` outputs remain.

## CPU CI initialization follow-up

Starting HEAD: `4366fee9fe35a7e4373b488cddb68622d07cdb93`. The first S8 head,
`f029c678d7d49c477556c6bb85e4d9a557da180c`, already failed with the same LLVM
startup error (runs 46475957908 / 46476291146); it never passed this gate.
The POCL workflow uses CUT-only `tools/setup.jl` without `--s8`, the original
environment and stock JuliaC. The S8 manifest, JuliaC patch and bundle audit hook
therefore do not cause this failure.

S8 expanded `app/stubs.jl` to disable `LLVMExtra_jll.__init__` but left
`LLVM.__init__` active. A non-bundled executable can still see Julia's libLLVM,
so LLVM tries to initialize its extension library after its JLL initializer was
disabled. The resulting platform error is misleading. The sealed launcher now
also stubs the build-only LLVM initializer, under the existing runtime-codegen
guard; generated-function library setup used while compiling remains intact.
No Julia version pin, workflow change or verifier relaxation is needed.

Continuing past startup exposed four trim errors in the CUT cache-miss probe:
its runtime `isdefined` check retained references to S8-only compatibility APIs.
That feature check is now `@static`, excluding absent APIs from the CUT graph
while retaining the negative compatibility checks when S8 is applied.

Local CPU-only verification on Julia **1.13.4**, using the supplied fallback
binary and shared default depot, reproduced the exact original startup failure.
With the fixes, CUT release-failure and cache-miss compiled cleanly (0/0 by the
unchanged POCL gate) and both binaries exited 0. Stock JuliaC emits no summary
for these clean builds. The unstubbed KA/POCL probe reported **423 errors / 4
warnings**, within the unchanged **445/4** baseline. These builds used the same
inputs and CLI options as CI; no CI run was triggered.
The fresh S8 cache-miss build also compiled cleanly and exited 0 with
`--cache-only`, including both typed compatibility rejections. The verifier audit
test passed its real-error/fatal-propagation checks. The S8 vadd launcher also
compiled cleanly, exercising generated host calls with LLVM's runtime initializer
stubbed. `tools/test-s8.jl` stopped at its required `CUDACore.functional(true)`
assertion because this host has no
CUDA driver; GPU execution and the full workflow were not rerun.

## Three-argument registration follow-up

Starting HEAD verified: `4a245fbc2e5147d7b989dbbec5e055bcd26482eb`.
S8 now preserves CUT's `AOTImage(F, TT, cubin)` registration. Unknown capture toolkit
(`v"0"`) skips only the toolkit/driver-version check; the SM from ELF `e_flags` still
requires the same compute-capability major and a sufficient minor. With no SM flags,
that requirement is also unknown. Prefer the keyword metadata form documented in
`app/README.md` for full compatibility checks.

A fresh `tools/setup.jl "$TMPDIR/s8-followup" --s8` applied the revised patch cleanly.
`tools/validate-s8.py` passed all probes (including sealed three-argument registration,
inferred registry lookup, known/unknown SM and driver/capability cases), six 0/0 builds,
and 12/12 runs on both A5000s. `app/test-ka-cache.jl` also passed. Updated inventories and `validation.json` below record
this follow-up. All bundles were deleted; retained task scratch was 14 MiB, build and
outputs each 4 KiB, logs 152 KiB. Builds/precompiles ran serially with at least 6 GiB
free memory. The DiffEqGPU application was not rebuilt; the optional provider-sentinel
and per-context driver-query refinements are deferred.

## Change and supported scope

See [patch application and rationale](../patches/S8-README.md). CUT-01..06 apply first.
S8-01 gates CUDACore's heavy toolkit imports, initialization checks and compiler
precompile workload on GPUCompiler's existing `runtime_codegen` preference. JIT remains
the default. `local_toolkit` and `local_compiler` remain defined in both modes, using
the JLL preference namespace priority (including the legacy `version="local"` form).
Sealed provider bindings and the JLL bindings imported by downstream code remain
explicitly defined as `nothing`; the toolkit modules themselves are not imported by
CUDACore. Preference setters share named `TOOLKIT_JLLS` package identities.

The six launchers use CUDACore's driver API for allocation, copies, streams, module
loading and launches. They do not need `libcudart`; CUDACore's host libcudart calls were
version queries. Sealed `runtime_version()` / `compiler_version()` retain explicit
missing-toolkit errors, and `driver_version()` reports the real driver API version.
No toolkit version is fabricated.

The new AOT registration metadata restores the deployment compatibility diagnostic.
The existing cubins embed ptxas **13.3.73** (vadd) and **13.5.37** (KA and broadcast).
Their `*-meta.toml` files record `capture_ptxas`, `capture_toolkit`, PTX, arch, and
`min_compute_capability="8.6"`. `assemble.jl` records these fields when assembling new
cubins. Build-time registration checks toolkit/ptxas consistency and stores the version
and capability in `AOTImage`; no TOML parsing or toolkit load occurs at runtime.

At first launch, before `CuModule` loads the image, CUDACore checks `driver_version()`
and device capability. A mismatch throws typed `AOTCompatibilityError` with the capture,
driver and GPU requirements, rather than an opaque driver image error. Cubins preserve
CUDA 11+ same-major minor-version compatibility: a CUDA 13.5 cubin is allowed on this
CUDA 13.4 driver. Baseline cubins require the same SM major and a sufficient minor.
Driver-free tests cover an older driver major, insufficient/wrong-major SM and an
older same-major driver minor that is accepted. The native errors program exercises
both typed rejection paths and their printed diagnostic with 0/0 trim results.

S8-02 makes `CUDA_Driver_jll compat=false` (also the string `"false"`) select no artifact
or generated wrapper. Its deliberately unmatched `tegra="system"` tag matches none of
the compatibility artifacts. One preference helper also supplies CUT-05's
`SYSTEM_DRIVER_ONLY`; artifact selection and loading agree. The module still supplies
the system driver name and records the compile-time preference. The JIT twin with
`compat=false` also loses `cuda_inspect_driver`; this is harmless because
`inspect_driver` checks `@isdefined` before using that helper.

S8-03 adds explicit `--bundle-no-artifacts`. JuliaC/PackageCompiler otherwise scan the
whole manifest, including build-only JLLs, irrespective of what survives trim.
The option skips package artifact collection/copying while retaining the normal Julia,
stdlib libraries and certificates. Default bundling is unchanged. CLI checks cover the
default, explicit opt-out, required `--bundle`, and incompatible lazy-artifact flag.
The applications retain ten initializer stubs for unused compiler/PoCL JLLs and one
for build-only LLVM; the driver is never stubbed. Merely making libraries lazy does
not stop initializer artifact lookup.

Artifact-free deployment is established for these **six CUDACore-only launchers**.
The separate sealed CUDA/cuBLAS load check uses the shared depot with the packages'
JLL dependencies present, and calls `cuBLAS.version()`. The CUDA umbrella additionally
imports CUDATools and its compiler JLL. `runtime_codegen=false` does not suppress those
downstream imports. This does **not** establish a trimmed cuBLAS/cuFFT/cuDNN bundle:
copying runtime libraries alone does not establish correct JLL initialization, artifact
lookup, other CUDA imports or host paths after trimming. Such applications need their
own artifact selection, initializer audit and trim/run validation. This work does not
make Pkg installation artifact-free or make plain `--bundle` infer runtime dependencies.

## Pinned setup

The checked-in `environment-s8/{Project,Manifest,LocalPreferences}.toml` pins CUDACore,
CUDA and cuBLAS 6.5.1, GPUCompiler 2.25.0, GPUArrays 12.3.0, GPUToolbox 3.7.0,
KernelAbstractions 0.10.9, CUDA_Driver_jll 13.5.0+1, CUDA_Runtime_jll 0.25.0+3,
CUDA_Compiler_jll 0.6.8+0, LLVM 10.8.1, JuliaC 0.3.12, PackageCompiler 2.4.5,
JLLWrappers 1.8.0 and LazyJLLWrappers 1.2.7. MozillaCACerts_jll 2026.10.20 and
PCRE2_jll 10.47.0+0 are fixed in that manifest rather than drifting during setup.
Actual bundled stdlib libraries still come from Julia 1.13.3.

Setup copies this environment and instantiates **without resolving or `Pkg.develop`**;
JuliaC is a relative path dependency in both project and manifest. The boot environment
resolves only to locate the exact pristine package releases. Setup commits each applied
S8 patch in `src/<package>` with an `S8: <patch filename>` message, like CUT.
The sealed preferences are `runtime_codegen=false`, driver `compat=false`, runtime
`version="13.3"`, `local=false`, and `lazy_libraries=true`. The JIT twin changes only
`runtime_codegen=true`. JuliaC's temporary project copies can still emit Pkg hash
warnings after path/preference rewriting; these are separate from trim diagnostics.

## Sizes

Allocated bytes below use GNU `du -B1`; inventories also retain regular file sizes and
every retained file. MiB/GiB use powers of 1024. The baseline was measured before S8
from starting HEAD `20bd38e054de5d6d3ad18fe84c7229f0ec25151b`.

| Component | Before, unstripped bytes | S8, unstripped bytes | S8, stripped bytes |
| --- | ---: | ---: | ---: |
| Executable directory | 16,904,192 | 15,110,144 | 8,466,432 |
| Julia/stdlib libraries | 96,063,488 | 96,063,488 | 67,645,440 |
| share directory (including certificates) | 2,952,417,280 | 208,896 | 208,896 |
| Root directory | 4,096 | 4,096 | 4,096 |
| **Total** | **3,065,389,056** | **111,386,624** | **76,324,864** |

S8 itself saves `share/` (**2.95 GB to 0.2 MB**) plus approximately **1.8 MB in bin/**.
The unstripped library payload is unchanged; all library shrink in the last column is
from `strip --strip-debug`. No Julia/stdlib libraries were removed. The payload includes
OpenBLAS, libblastrampoline, SuiteSparse and the Julia runtime. See the exact
[unstripped](s8/p2-all-unstripped.json) and [stripped](s8/p2-all-stripped.json) inventories.

The original artifact inventory follows; every after value is zero. Artifact names,
hashes and sizes are retained in [before.json](s8/before.json).

| JLL / artifact | Before, allocated bytes | After |
| --- | ---: | ---: |
| CUDA_Runtime_jll | 1,478,418,432 | 0 |
| CUDA_Compiler_jll (ptxas, nvdisasm, libdevice, etc.) | 510,504,960 | 0 |
| CUDA_Driver_jll compatibility payload | 496,402,432 | 0 |
| pocl_standalone_jll | 322,981,888 | 0 |
| SPIRV_LLVM_Backend_jll | 25,047,040 | 0 |
| NVPTX_LLVM_Backend_jll | 24,449,024 | 0 |
| SLEEF_jll | 22,220,800 | 0 |
| LLVMExtra_jll | 20,574,208 | 0 |
| SPIRV_Tools_jll | 12,128,256 | 0 |
| LIEF_Patchelf_jll | 11,005,952 | 0 |
| Hwloc_jll | 9,191,424 | 0 |
| XML2_jll / XML2 | 5,582,848 | 0 |
| Libiconv_jll / Libiconv | 4,468,736 | 0 |
| LLVMOpenMP_jll | 3,121,152 | 0 |
| LMDB_jll | 2,404,352 | 0 |
| LibTracyClient_jll | 1,748,992 | 0 |
| tree_sitter_llvm_jll | 1,392,640 | 0 |
| Libiconv build log | 126,976 | 0 |
| Xorg_libpciaccess_jll | 114,688 | 0 |
| tree_sitter_ptx_jll | 110,592 | 0 |
| tree_sitter_gcn_jll | 69,632 | 0 |
| tree_sitter_spirv_jll | 49,152 | 0 |
| Libiconv extract log | 40,960 | 0 |
| XML2 build log | 28,672 | 0 |
| XML2 extract log | 24,576 | 0 |


## Final six-program validation

Each is a full relocatable `--bundle --experimental --trim=safe` build. Bundles were
measured, stripped, run on both GPUs, then deleted before the next build. All final
inventories contain zero package artifact bytes. [validation.json](s8/validation.json)
records verifier results, phase timings, full-build evidence, free memory before every
build, and both GPU exit codes/output streams.

| Program | Standard bundle bytes | After strip, bytes | Trim errors/warnings | GPU 0 / GPU 1 exits |
| --- | ---: | ---: | --- | --- |
| p2-aot | 110,223,360 | 75,763,712 | 0 / 0 | 0 / 0 |
| p2-ka | 110,227,456 | 75,784,192 | 0 / 0 | 0 / 0 |
| p2-broadcast | 110,604,288 | 75,976,704 | 0 / 0 | 0 / 0 |
| p2-all | 111,386,624 | 76,324,864 | 0 / 0 | 0 / 0 |
| p2-errors | 109,297,664 | 75,264,000 | 0 / 0 | 0 / 0 |
| p2-release-failure | 107,278,336 | 74,108,928 | 0 / 0 | 0 / 0 |

The original **9–12 second** measurements were full application builds with populated
package caches, not cold package-precompile measurements. New verbose logs confirm
fresh `--output-o <new temporary path>/image.o.a --output-incremental=no --trim=safe`
compilation, nonzero object size, native `gcc` linking with that object and fresh bundle
assembly. No application compile/link stage is skipped. Current phase timings are:

| Program | Total seconds (rounded) | Package setup/precompile s | Application compile s | Link s |
| --- | ---: | ---: | ---: | ---: |
| p2-aot | 129 | 119.90 | 7.44 | 0.074 |
| p2-ka | 11 | 1.99 | 7.84 | 0.072 |
| p2-broadcast | 11 | 2.01 | 7.44 | 0.081 |
| p2-all | 11 | 2.00 | 8.24 | 0.075 |
| p2-errors | 10 | 1.98 | 6.84 | 0.071 |
| p2-release-failure | 9 | 2.05 | 6.04 | 0.070 |

The first follow-up build spent 119.90 seconds in package setup/precompilation and
7.44 seconds in application compilation (129 seconds total). Warm builds took 9–11
seconds, including about 2 seconds of package setup and 6.04–8.24 seconds of fresh
application compilation. These cache costs are included in elapsed build time.

Julia 1.13.3's verifier normally prints its summary only when diagnostics are nonzero.
`build-bundle.sh` now records `errors=unknown warnings=unknown` if the summary is absent,
so the validator rejects missing evidence even after exit 0. A small build-only
[verifier audit hook](../app/trim-audit.jl) invokes the original verifier once, forwards
its diagnostics and fatal exception, and emits an explicit 0/0 summary only after it
returns with an empty diagnostic log. It flushes before object-generation exit.
A direct test uses a real unresolved C entrypoint to verify error counts and fatal
propagation; intermediate native errors also propagated rather than producing false
0/0. The new formatter initially exposed two trim errors from one long vararg `print`;
splitting it into short calls fixed them. Failed/unknown intermediate builds are not
counted as passes.

All final bundle and precompile steps ran serially. The validator waits below 6 GiB
`MemFree` (stricter than `MemAvailable`); earlier waits did occur while other host work
was active. Final build memory readings are retained in the JSON. The programs normally
produce no stdout on success; release-failure checks its captured stderr internally.

## Load, JIT and patch reproduction

The validation script runs the verifier-audit test, core-only policy/CLI probe, sealed
CUDA/cuBLAS load/precompile probe and AOT registry/compatibility tests in separate
processes before the matrix. The core-only probe asserts that no runtime, compiler or
NVPTX JLL module is loaded; disabled bindings are defined. The separate full CUDA load
passes without undeclared-binding warnings. The new probe initially exposed a direct
CUDATools import of `CUDACore.CUDA_Runtime_jll`; preserving that disabled binding fixed it.

On **each GPU**, `app/test-jit.jl` with `runtime_codegen=true` and no registrations prints:

```text
runtime_codegen=true: ordinary @cuda, KA and broadcast compile/launch PASS without registrations
runtime=13.3.0 compiler=13.3.73 driver=13.4.0
```

This checks vector-add, KA saxpy and GPUArrays broadcast numerical results. Both exit 0.
The driver helper is absent in this twin as documented above.

The final patches were reapplied with `tools/setup.jl "$TMPDIR/s8-final-repro" --s8`.
CUDACore, CUDA_Driver_jll and JuliaC files are byte-identical to the final tested sources;
all three generated package repositories are clean with their S8 commits. The fresh
project, manifest and preferences match the checked-in pinned files byte for byte after
instantiation. [regressions.json](s8/regressions.json) records the preceding review's probe/JIT outcomes,
patch hashes and fresh package commit IDs.

Reproduce with the shared default depot, `julia +1.13` from PATH, and no depot override:

```sh
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
julia +1.13 --startup-file=no tools/setup.jl "$PWD/work-s8" --s8
export PROJECT="$PWD/work-s8/environment"
python3 tools/validate-s8.py
# After checking at least 6 GiB free memory, run each JIT command sequentially:
CUDA_VISIBLE_DEVICES=0 timeout 600 julia +1.13 --startup-file=no --project=work-s8/jit-env app/test-jit.jl
CUDA_VISIBLE_DEVICES=1 timeout 600 julia +1.13 --startup-file=no --project=work-s8/jit-env app/test-jit.jl
```

The matrix invokes `BUNDLE_ARTIFACTS=none bash app/build-bundle.sh "$program" "s8-$program"`.
The script invokes the stock JuliaC CLI with `--bundle-no-artifacts --verbose
--experimental --trim=safe`, using absolute input/project/bundle paths from `build/`.
Verbose child commands receive only build environment inputs. Each bundle is measured
with `tools/s8-measure.py`, stripped for nonsymlink ELF files, run with
`CUDA_VISIBLE_DEVICES=0` and `1` through `app/run-gpu.sh`, then removed.

Actual final validation used `$TMPDIR/s8-repro/{environment,jit-env}`; the final fresh
setup comparison used `$TMPDIR/s8-final-repro`. Final retained scratch: work 14 MiB,
build 4 KiB, logs 212 KiB, outputs 4 KiB (empty), task-private temporary directory 28 MiB.
No toolkit artifacts or bundle outputs are retained in task scratch.

## Upstream notes

* S8-02 belongs in the Yggdrasil recipe that generates CUDA_Driver_jll, rather than only
  in the generated wrapper repository.
* S8-03's explicit global artifact omission suits these applications. An upstream design
  should consider per-package exclusions for mixed runtime/build dependencies.
* Sealed `runtime_version()` / `compiler_version()` retain explicit `ErrorException`
  diagnostics. A typed missing-toolkit error is an upstream API refinement, separate
  from the typed AOT driver/capability error implemented here.

## GPU revalidation after LLVM startup fix

Revalidated `dbb774014bcee268123921fa89595020f1ad57c7` on 2026-11-30 with
`julia +1.13` (1.13.3), NVIDIA driver 615.71.09, and both RTX A5000s (devices 0 and 1).
Fresh sources were prepared with `tools/setup.jl work --s8` and, separately,
`tools/setup.jl work/cut` for the default CUT path, using the shared default depot.

* `python3 tools/validate-s8.py`: all six `--bundle --trim=safe` builds returned
  0 errors / 0 warnings, and all 12 GPU runs passed. Every bundle was removed.
  Its prerequisite tests passed: `tools/test-trim-audit.jl`, `tools/test-s8.jl`,
  `tools/test-s8-load.jl` (sealed `using CUDA, cuBLAS`), and `app/test-cache.jl`,
  including typed driver/capability rejections and legacy three-argument registration.
* `app/test-jit.jl` in `work/jit-env` passed on each GPU: ordinary `@cuda`, KA,
  and broadcast compilation and numerical checks without registrations.
* Default non-S8 CUT: `app/build.sh` built the six `p2-*-local.jl` programs
  (`aot`, `ka`, `broadcast`, `all`, `errors`, `release-failure`) with `--trim=safe`,
  each reporting exit 0 and 0 errors / 0 warnings. All 12 runs through
  `app/run-gpu.sh` passed across devices 0 and 1, covering LLVM startup and the
  statically excluded S8 compatibility branch in CUT's error program.

No code changes were needed. Builds and precompiles ran serially; CUT builds waited
while free memory was below 6 GB. No bundle outputs or binaries are committed.
