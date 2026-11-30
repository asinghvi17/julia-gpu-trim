# Reproducing the builds and the GPU validation

This is the archive's historical reproduction guide, with repository paths updated.
The supplied task context reports subsequent 12/12 validation on two RTX A5000s;
the original GPU checklist below is retained as the procedure for re-validation.
For the newly measured CPU lane, see [LOCAL-RUN](../ci/pocl/LOCAL-RUN.md).

Everything here was exercised on a CPU-only host with Julia 1.13.2 and the default shared depot. The integration baseline and the
GPU box use Julia 1.13.3; nothing below depends on the patch version. Only the `--trim=safe`
builds, the CPU probes and the from-patches reproduction have been run here; the GPU runs were pending when this historical report was written.

## 1. Sources and environment (once per machine, ~5 min)

```sh
cd <this repository>
julia +1.13 --startup-file=no tools/setup.jl "$PWD/work"
```

This installs the pinned packages and CUDA artifacts into the default depot (the default shared depot;
do not set `JULIA_DEPOT_PATH` to anything else), copies the pristine release sources to
`work/src/<pkg>` as git repositories tagged `pristine`, applies `patches/cuda/CUT-*.patch`
(one commit each), and writes two environments:

- `work/environment` — the sealed environment (`runtime_codegen = false`,
  `CUDA_Driver_jll compat = false`, `CUDA_Runtime_jll version = "13.3"`), identical to
  `environment` with path dependencies into `../src`;
- `work/jit-env` — the same with `runtime_codegen = true`, for capture scripts and JIT checks.

The pins: CUDACore 6.5.1, GPUCompiler 2.25.0, GPUArrays 12.3.0, GPUToolbox 3.7.0,
KernelAbstractions 0.10.9, CUDA_Driver_jll 13.5.0+1, LLVM 10.8.1, JuliaC 0.3.12,
CUDA_Runtime_jll 0.25.0+3, CUDA_Compiler_jll 0.6.8+0, JLLWrappers 1.8.0,
LazyJLLWrappers 1.2.7.

## 2. Trimmed builds (one at a time, ~1–3 min each, serial precompilation)

```sh
export PROJECT="$PWD/work/environment" BUILD_ROOT="$PWD/work/build" LOG_ROOT="$PWD/work/logs"
bash app/build.sh p2-aot-local
bash app/build.sh p2-ka-local
bash app/build.sh p2-broadcast-local
bash app/build.sh p2-all-local
bash app/build.sh p2-errors-local
bash app/build.sh p2-release-failure-local
```

`build.sh` runs the stock JuliaC CLI (`--experimental --trim=safe`, `JULIA_NUM_PRECOMPILE_TASKS=1`,
`timeout 40m`) and prints `exit=… errors=… warnings=…` parsed from the verifier's summary
line (which only appears when a count is nonzero). Expected: `exit=0 errors=0 warnings=0`
for all six. `JULIA` defaults to `julia +1.13`; set it to a binary path if there is no
juliaup launcher. The executables land in `$BUILD_ROOT/<program>/<program>`. A build with a
known-bad program, `bash app/build.sh negative-control`, must report 2 errors.

The `-local` programs embed the shared depot's artifact directory; `p2-all-bundle`/
`p2-ka-bundle` with `app/build-bundle.sh` are the relocatable variants from the
integration (not built here: no bundle builds on this host).

## 3. GPU runs (the open item)

On the GPU box, for each GPU:

```sh
export CUDA_VISIBLE_DEVICES=0   # then 1
bash app/run-gpu.sh "$BUILD_ROOT"/p2-{aot,ka,broadcast,all,errors,release-failure}-local/*-local
```

Each binary exits 0 on success; nonzero codes are the program's own checks (see the
`@main` bodies). `p2-errors` now expects the cache miss as `CUDACore.AOTCacheMiss` and the
`threads=0` launch as the diagnosed `ErrorException` ("Block dimensions … are not
positive"), like the JIT. `p2-release-failure` takes an optional path for the captured
report. Without arguments, `run-gpu.sh` runs the programs as ordinary Julia scripts in the
sealed environment (`julia --project=work/environment app/<p>.jl`), which checks
the sealed code path untrimmed.

Items that specifically need GPU confirmation:

1. `vadd.cubin` was re-captured (sm_86, PTX 7.1, Julia 1.13.2) and re-assembled with the
   pinned ptxas; its entry and SM are checked at registration, but it has not been launched.
2. The finite cleanup dispatcher (S1), the context-restoring release path (S3) and the
   `destroy_later`/`discard` forms (S5) replace the paths the integration validated on both
   GPUs; `p2-all` exercises them (allocation, kernels, GC, the periodic drainer).
3. The `OncePerProcess` pools (`host_pool`, `unified_pool`) and `runtime_version`/
   `compiler_version` after F2.
4. `tools/test-diagnostics.jl` and `tools/test-periodic-gpu.jl` in an ordinary Julia
   process with `--project=work/environment`.

## 4. CPU checks (optional, as run here)

```sh
J="julia +1.13 --startup-file=no"
$J --project=work/environment tools/lifecycle.jl
$J --project=work/jit-env     tools/lifecycle.jl
$J --project=work/environment app/test-cache.jl
$J --project=work/environment app/test-ka-cache.jl
$J --project=work/environment tools/test-memo.jl
"$BUILD_ROOT"/p2-release-failure-local/p2-release-failure-local   # exits 0, no GPU needed
```

## 5. Re-capturing kernels (only if a kernel or its signature changes)

```sh
$J --project=work/jit-env app/capture.jl            # vadd.ptx, vadd-meta.toml
$J --project=work/jit-env app/capture-ka.jl         # ka-saxpy.ptx
$J --project=work/jit-env app/capture-broadcast.jl  # broadcast.ptx
$J --project=work/environment app/assemble.jl vadd ka-saxpy broadcast
```

Capture runs on a CPU-only host (explicit sm_86 target, no device); `assemble.jl` uses the
pinned `CUDA_Compiler_jll` ptxas. The registrations verify entry and SM from the cubin, so a
stale cubin fails at build time. Regenerate `app/SHA256SUMS` afterwards.

## 6. Regenerating the patches and STATS.json

```sh
python3 -I tools/export-patches.py work/src patches/cuda
```

(the third argument, the FINAL patch directory, is optional and only feeds the "before"
numbers).
