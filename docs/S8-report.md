# S8: sealed CUDA toolkit removal

Review follow-up: source fixes and pinned setup are committed. The original measurements
below are retained pending the new six-program matrix, CUDA/cuBLAS load probe and JIT
regression. Revalidation is waiting for the shared host to reach 6 GiB `MemFree`; these
original passes are not claimed as tests of the review fixes.

Measured on 2026-11-30 on juliahub-omniverse: two NVIDIA RTX A5000 (sm_86),
driver 615.71.09, driver API 13.4, Julia 1.13.3, Linux x86_64.
Stripping used GNU Binutils for Ubuntu 2.46.

The combined bundle fell from **3,065,389,056 bytes (2.855 GiB)** to
**111,370,240 bytes (106.2 MiB)** with the toolkit/runtime policy and explicit artifact
omission. Standard `strip --strip-debug` reduces it to **76,312,576 bytes (72.8 MiB)**.
The stripped bundle is 97.5% smaller than the original unstripped bundle. Stripping is a
separate, optional packaging step; the unstripped result already contains zero artifacts.
The system driver is discovered on the host and is not copied into the bundle.

All six final builds have **0 trim verifier errors / 0 warnings** and **12/12 GPU runs
pass**. All measured bundles, including failed intermediate attempts, were deleted.
Only patches, programs, logs summarized below, and small measurement JSON files remain.

## Change and scope

See [patch application and rationale](../patches/S8-README.md). S8-01 gates CUDACore's
toolkit imports/checks/precompilation on the existing GPUCompiler `runtime_codegen`
preference. S8-02 makes `CUDA_Driver_jll compat=false` select no artifact or wrapper;
the package still supplies the system driver library name. JIT remains the default.

The host array/launch path uses the **driver API**, including memory allocation, copies,
streams, synchronization, module loading and launches. The only `libcudart` calls in
CUDACore are version queries. The initializer and context creation had toolkit-version
checks; these now run only with runtime codegen. The selection flags remain defined
from compile-time preferences in sealed mode; the disabled provider bindings are
explicitly `nothing`, and downstream packages select and import their own providers. A sealed `runtime_version()` or
`compiler_version()` throws an explicit missing-toolkit diagnostic. `driver_version()`
still returns the real driver's API version. No toolkit version is fabricated.

Package-side conditional imports alone cannot reduce this version of JuliaC's bundle:
`JuliaC/src/bundling.jl` passes the instantiated project to
`PackageCompiler.bundle_artifacts`, whose `load_all_deps(ctx)` scans the whole manifest.
That includes compiler, PoCL and build-tool JLLs even when no code referencing them
survives trim. S8-03 adds a small generic, explicit `--bundle-no-artifacts` option;
the default bundling behavior is unchanged. It skips artifact collection/copying, while
retaining Julia/stdlib libraries and certificates. CLI tests cover the default,
the explicit opt-out, the required `--bundle`, and the incompatible lazy-artifact flag.

The existing application-only stub list grows from four to ten initializers: PoCL,
Hwloc, XML2, Libiconv, LLVMExtra, LMDB, SLEEF, SPIRV LLVM backend, SPIRV tools and
libpciaccess. Lazy dlopen does not prevent their initializers from resolving artifact
paths. These are unused compiler/PoCL facilities in these CUDA applications. The driver
is not stubbed; the CUDA runtime/compiler/NVPTX JLLs are not imported in sealed mode.

The six CUDACore-only launchers support artifact-free deployment. Ordinary sealed
`using CUDA` and `using cuBLAS` are separate load/precompile checks against the shared
depot, with their dependencies present. The CUDA umbrella also imports CUDATools and
its compiler JLL; `runtime_codegen=false` does not suppress downstream package imports.
A trimmed cuBLAS/cuFFT/cuDNN application is not established by these results. Copying
runtime libraries alone does not establish that JLL initialization, artifact lookup,
other imports and host call paths work after trimming. Such applications require their
own artifact selection, initializer audit and trim/run validation. This does not make
Pkg installation artifact-free or make plain `--bundle` infer runtime dependencies.

## Versions and preferences

The pinned CUDA environment uses CUDACore 6.5.1, GPUCompiler 2.25.0, GPUArrays 12.3.0,
GPUToolbox 3.7.0, KernelAbstractions 0.10.9, CUDA_Driver_jll 13.5.0+1,
CUDA_Runtime_jll 0.25.0+3, CUDA_Compiler_jll 0.6.8+0, LLVM 10.8.1, JuliaC 0.3.12,
PackageCompiler 2.4.5, JLLWrappers 1.8.0 and LazyJLLWrappers 1.2.7.
CUT-01..06 are applied first. Only the three packages named in the S8 patches receive
additional package changes. The sealed environment has `runtime_codegen=false`,
`CUDA_Driver_jll compat=false`, CUDA runtime `version="13.3"`, `local=false`,
`LazyJLLWrappers lazy_libraries=true`. The JIT twin changes only `runtime_codegen=true`.

S8 setup now copies the checked-in `environment-s8/{Project,Manifest,LocalPreferences}.toml`
and instantiates without resolving or calling `Pkg.develop`. JuliaC is a relative path
dependency in both files. MozillaCACerts_jll 2026.10.20 and PCRE2_jll 10.47.0+0 are fixed
in that manifest, together with CUDA/cuBLAS 6.5.1 for the downstream load check. A fresh
instantiation leaves the manifest byte-identical. Setup commits each S8 patch in
`src/<package>` with an `S8: <patch filename>` message, just like the CUT patches.
The boot environment resolves only to locate the exact release sources; its indirect
versions do not replace the sealed manifest.

The JIT version probe reports `runtime=13.3.0 compiler=13.3.73`,
`NVPTX backend=23.1.2+3`, `driver=libcuda.so.1 API=13.4.0`, and
`compat artifact=false`; all three toolkit modules are loaded in JIT mode.

## Measurements

Sizes below are allocated bytes from GNU `du -B1`; JSON also records the sum of regular
file sizes, excluding symlinks, and every retained file. MiB/GiB use powers of 1024.
The original bundle was measured before changing sources or application stubs.
The starting repository HEAD was `20bd38e054de5d6d3ad18fe84c7229f0ec25151b`.

| Component | Before, unstripped bytes | S8, unstripped bytes | S8, stripped bytes |
| --- | ---: | ---: | ---: |
| Executable directory | 16,904,192 | 15,093,760 | 8,458,240 |
| Julia/stdlib libraries | 96,063,488 | 96,063,488 | 67,641,344 |
| share directory (including certificates) | 2,952,417,280 | 208,896 | 208,896 |
| Root directory | 4,096 | 4,096 | 4,096 |
| **Total** | **3,065,389,056** | **111,370,240** | **76,312,576** |

S8 itself removes the `share/` artifact payload (2.95 GB to 0.2 MB) and about 1.8 MB
from `bin/`. The library directory is unchanged before stripping; all of its reduction
in the last column comes from `strip --strip-debug`.

The final library payload includes OpenBLAS, libblastrampoline, SuiteSparse, the Julia
runtime and the other stdlib/system-support libraries copied by stock JuliaC. No
library removal was applied to that set; stripping removes ELF debug sections only.
The [combined inventory](s8/p2-all-stripped.json) lists exact per-file sizes.

The original artifact inventory follows. Each after value is **zero bytes**, including
the compatibility driver. Artifact names/hashes and exact sizes are retained in
[before.json](s8/before.json).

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

These are full relocatable `--bundle --experimental --trim=safe` builds of the six
programs, not merely local binaries relying on the shared artifact directory.
All were measured, stripped, run on both GPUs, then deleted before building the next.
The [machine-readable results](s8/validation.json) include free memory before every
build, verifier summaries and both exit codes/output streams.

| Program | Standard bundle bytes | After strip, bytes | Trim errors/warnings | GPU 0 / GPU 1 exits |
| --- | ---: | ---: | --- | --- |
| p2-aot | 110,202,880 | 75,755,520 | 0 / 0 | 0 / 0 |
| p2-ka | 110,211,072 | 75,776,000 | 0 / 0 | 0 / 0 |
| p2-broadcast | 110,583,808 | 75,968,512 | 0 / 0 | 0 / 0 |
| p2-all | 111,370,240 | 76,312,576 | 0 / 0 | 0 / 0 |
| p2-errors | 109,228,032 | 75,223,040 | 0 / 0 | 0 / 0 |
| p2-release-failure | 107,274,240 | 74,108,928 | 0 / 0 | 0 / 0 |

Build outputs were respectively:

```text
exit=0 errors=0 warnings=0 seconds=11
exit=0 errors=0 warnings=0 seconds=12
exit=0 errors=0 warnings=0 seconds=12
exit=0 errors=0 warnings=0 seconds=12
exit=0 errors=0 warnings=0 seconds=11
exit=0 errors=0 warnings=0 seconds=9
```

The programs themselves normally produce no stdout on success. The release-failure
probe checks the captured diagnostic internally. The validation script reports
`<program>: PASS (bundle removed)` only after both executions exit 0.
Before the broadcast build, it waited once because free memory was 5,972,865,024 bytes;
the eventual build started with 7,636,111,360 bytes free. Only one build/precompile ran
at a time in this worker.

## Exact commands

Initial measurement, before S8 edits:

```sh
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
julia +1.13 --startup-file=no tools/setup.jl work
bash app/build-bundle.sh p2-all s8-before
cat logs/s8-before.log logs/s8-before.log.exit
du -B1 -d 1 outputs/s8-before
du -B1 -d 3 outputs/s8-before/share/julia/artifacts
# Match artifact directory hashes to each dependency's Artifacts.toml via Pkg.dependencies().
# The measured JLL/hash/size mapping is saved in s8/before.json.
rm -r outputs/s8-before
```

Reproduce the final state from a fresh directory (shared default depot; no depot overrides):

```sh
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
julia +1.13 --startup-file=no tools/setup.jl "$PWD/work-s8" --s8
export PROJECT="$PWD/work-s8/environment"
julia +1.13 --startup-file=no --project="$PROJECT" tools/test-s8.jl
python3 tools/validate-s8.py
```

`validate-s8.py` executes these steps sequentially for each of the six programs:

```sh
BUNDLE_ARTIFACTS=none bash app/build-bundle.sh "$program" "s8-$program"
python3 tools/s8-measure.py "outputs/s8-$program" "docs/s8/$program-unstripped.json"
# For every nonsymlink ELF file, identified by its four-byte ELF magic:
strip --strip-debug "$file"
python3 tools/s8-measure.py "outputs/s8-$program" "docs/s8/$program-stripped.json"
CUDA_VISIBLE_DEVICES=0 bash app/run-gpu.sh "outputs/s8-$program/bin/$program-bundled"
CUDA_VISIBLE_DEVICES=1 bash app/run-gpu.sh "outputs/s8-$program/bin/$program-bundled"
rm -r "outputs/s8-$program"
```

`build-bundle.sh` invokes the stock CLI with the patched generic option:

```sh
timeout 40m julia +1.13 --startup-file=no --project="$PROJECT" \
  -e 'using JuliaC; JuliaC.main(ARGS)' -- \
  --output-exe "$program-bundled" --bundle "$bundle" --bundle-no-artifacts \
  --experimental --trim=safe --project "$PROJECT" "$PWD/app/$program-bundle.jl"
```

The script runs JuliaC from the repository's `build/` directory and uses absolute input,
project and bundle paths. Local validation in this attempt used `work/environment`;
the reproduction commands above intentionally choose a fresh `work-s8` directory.

## Additional evidence and intermediate findings

An earlier successful combined build was also run unstripped on both GPUs, then stripped
and run on GPU 0. It was moved under `$TMPDIR/s8-relocated-all` and executed with:

```sh
env -i PATH=/usr/bin:/bin CUDA_VISIBLE_DEVICES=1 LD_DEBUG=libs \
  timeout 120 "$TMPDIR/s8-relocated-all/bin/p2-all-bundled" \
  > logs/s8-relocated-gpu1.log 2>&1
rm -r "$TMPDIR/s8-relocated-all"
```

Exit 0. The loader trace has zero `/artifacts/`, `libcudart` or `libnvptx` matches.
It finds and initializes `/usr/lib/x86_64-linux-gnu/libcuda.so.1`. `ldd` resolves the
Julia runtime libraries relative to the bundle. This extra build was 111,366,144 bytes
unstripped / 76,316,672 stripped; small executable/layout differences between builds
are why its numbers differ slightly from the final six-program matrix.

Intermediate artifact-free runs first exposed `LLVMExtra_jll`, then `LMDB_jll`
`InitError(..., ErrorException("Artifact not found"))`. Auditing the loaded JLLs led to
the explicit ten-entry application stub list. The next execution exposed the remaining
`runtime_version()` call in `create_context`; gating its toolkit-only compatibility
check completed the package change. These failed runs are not counted as passes.

The sealed policy/CLI probe prints:

```text
S8 sealed imports, system driver, version diagnostics and bundle CLI: PASS
```

It checks that none of the three CUDA toolkit JLL modules is loaded, the driver has no
compatibility product or library search directory, both version diagnostics work on
repeated calls, and the bundle flag has explicit/default/error behavior.

## Non-sealed JIT regression

Both commands exited 0, using the patched CUDACore and driver sources, with
`runtime_codegen=true` and no AOT registrations:

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=0 \
  timeout 600 julia +1.13 --startup-file=no --project=work/jit-env app/test-jit.jl \
  > logs/s8-jit-gpu0.log 2>&1
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=1 \
  timeout 600 julia +1.13 --startup-file=no --project=work/jit-env app/test-jit.jl \
  > logs/s8-jit-gpu1.log 2>&1
```

Each prints exactly:

```text
runtime_codegen=true: ordinary @cuda, KA and broadcast compile/launch PASS without registrations
```

This tests ordinary vector-add, KA saxpy and GPUArrays broadcast compilation and launch
on each GPU, checking their numerical results. The sealed probe independently verifies
that the toolkit modules are absent with `runtime_codegen=false`.

## Fresh patch reproduction and retained scratch

The saved patches were also applied by the final setup helper into a new root:

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 \
  julia +1.13 --startup-file=no tools/setup.jl "$TMPDIR/s8-repro" --s8 \
  > logs/s8-repro-setup.log 2>&1
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 \
  julia +1.13 --startup-file=no --project="$TMPDIR/s8-repro/environment" tools/test-s8.jl \
  > logs/s8-repro-probe.log 2>&1
```

Both exit 0. Comparing all package files, excluding `.git`, found the fresh CUDACore,
CUDA_Driver_jll and JuliaC source trees byte-identical to the tested sources. The fresh
probe prints the same PASS line above. No second six-program matrix is claimed for
this fresh root; the saved patches reproduce the sources used for the measured matrix.

Final `du -sh`: work 13 MiB, build 4 KiB, logs 264 KiB, outputs 4 KiB (empty),
task-private `$TMPDIR` 14 MiB. The shared default Julia depot was used throughout,
with `julia +1.13` from PATH and no depot override. No bundles or gigabyte payloads remain.

## Review fixes and compatibility metadata

S8-01 adds `AOTCompatibilityError` and checks capture requirements at the first launch,
before `CuModule` loads the cubin. Build-time registration reads `capture_ptxas`,
`capture_toolkit` and `min_compute_capability` from the existing metadata files; the
runtime image retains just the version and capability values. No runtime TOML parsing
or toolkit load is needed. The existing cubins embed ptxas 13.3.73 (vadd) and 13.5.37
(KA and broadcast); all target baseline sm_86, with minimum compute capability 8.6.
The check preserves CUDA 11+ same-major minor-version compatibility for cubins, and
rejects an older driver major or an incompatible SM before an opaque driver image
error. Driver-free tests cover both negative cases and a same-major older-minor pass;
the native errors program also exercises the typed failures and their printed message.

`validate-s8.py` now runs separate core-only, CUDA/cuBLAS-load and AOT diagnostic probes
before building. `build-bundle.sh` writes `errors=unknown warnings=unknown` when the
verifier summary is absent, which the validator rejects. Verbose build logs and the
validation JSON must show precompile invocation, fresh `--output-incremental=no`
compilation, compilation timing, object size and native linking. This will distinguish
ordinary package-cache reuse from a skipped application build when revalidation runs.

S8-02 shares one system-driver preference read with CUT-05's `SYSTEM_DRIVER_ONLY`.
Its deliberately unmatched `tegra="system"` platform tag selects no compatibility
artifact or generated wrapper. The JIT twin with `compat=false` also loses the wrapper's
`cuda_inspect_driver`; `inspect_driver` already checks `@isdefined`, so this is harmless.

## Upstream notes

* S8-02 belongs in the Yggdrasil recipe that generates CUDA_Driver_jll, rather than
  only in the generated wrapper repository.
* S8-03's explicit global artifact omission suits these applications. An upstream
  design should consider per-package exclusions for mixed runtime/build dependencies.
* Sealed `runtime_version()`/`compiler_version()` still use explicit `ErrorException`
  diagnostics. A typed missing-toolkit error is an upstream API refinement; it is
  separate from the typed AOT driver/capability error added here.
