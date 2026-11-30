# S8: sealed CUDA toolkit removal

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
checks; these now run only with runtime codegen. A sealed `runtime_version()` or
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

This deployment mode is specific to applications whose runtime uses no package
artifacts. cuBLAS/cuFFT/cuDNN or other artifact-backed libraries require their runtime
payloads. Ordinary Julia loading/building still uses compiler dependencies from the
shared depot. This does not make Pkg installation artifact-free, nor does it make the
plain `--bundle` flag automatically infer runtime artifact dependencies.

## Versions and preferences

The pinned CUDA environment uses CUDACore 6.5.1, GPUCompiler 2.25.0, GPUArrays 12.3.0,
GPUToolbox 3.7.0, KernelAbstractions 0.10.9, CUDA_Driver_jll 13.5.0+1,
CUDA_Runtime_jll 0.25.0+3, CUDA_Compiler_jll 0.6.8+0, LLVM 10.8.1, JuliaC 0.3.12,
PackageCompiler 2.4.5, JLLWrappers 1.8.0 and LazyJLLWrappers 1.2.7.
CUT-01..06 are applied first. Only the three packages named in the S8 patches receive
additional package changes. The sealed environment has `runtime_codegen=false`,
`CUDA_Driver_jll compat=false`, CUDA runtime `version="13.3"`, `local=false`,
`LazyJLLWrappers lazy_libraries=true`. The JIT twin changes only `runtime_codegen=true`.

The JuliaC path dependency is added with Pkg.develop; resolution updates the template's
stdlib metadata for MozillaCACerts_jll and PCRE2_jll to the current registry entries.
Actual bundled libraries come from the same Julia 1.13.3 installation before and after.
Pkg emits the template's existing manifest-hash warning during build setup; it is not a
trim verifier warning. The verifier counts below are zero.

The JIT version probe reports `runtime=13.3.0 compiler=13.3.73`,
`NVPTX backend=23.1.2+3`, `driver=libcuda.so.1 API=13.4.0`, and
`compat artifact=false`; all three toolkit modules are loaded in JIT mode.

## Measurements

Sizes below are allocated bytes from GNU `du -B1`; JSON also records the sum of regular
file sizes, excluding symlinks, and every retained file. MiB/GiB use powers of 1024.
The original bundle was measured before changing sources or application stubs.
The starting repository HEAD was `20bd38e054de5d6d3ad18fe84c7229f0ec25151b`.

| Component | Before, bytes | Final combined, bytes |
| --- | ---: | ---: |
| Executable directory | 16,904,192 | 8,458,240 |
| Julia/stdlib libraries | 96,063,488 | 67,641,344 |
| share directory (including certificates) | 2,952,417,280 | 208,896 |
| Root directory | 4,096 | 4,096 |
| **Total** | **3,065,389,056** | **76,312,576** |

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
