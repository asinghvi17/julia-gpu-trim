# KA saxpy with an embedded POCL SPIR-V image

Use `julia +1.13` from PATH and the default shared depot. Run commands serially.
`ROOT` must be a new scratch directory; setup verifies release source hashes and
copies sources before patching, without modifying depot package sources.

```sh
export ROOT="$TMPDIR/pocl-aot-work"
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
julia +1.13 --startup-file=no app/pocl-aot/setup.jl "$ROOT"
mkdir -p "$ROOT/pocl-cache"
export POCL_CACHE_DIR="$ROOT/pocl-cache"
export POCL_MAX_PTHREAD_COUNT=2
julia +1.13 --startup-file=no --project="$ROOT/jit-env" app/pocl-aot/test-jit.jl
julia +1.13 --startup-file=no --project="$ROOT/environment" app/pocl-aot/test-registry.jl
julia +1.13 --startup-file=no --project="$ROOT/environment" app/pocl-aot/test-contexts.jl
julia +1.13 --startup-file=no --project="$ROOT/environment" app/pocl-aot/main.jl
python3 app/pocl-aot/build.py --root "$ROOT"
```

`build.py` checks available memory, uses stock JuliaC with
`--experimental --trim=safe` under `timeout 40m`, writes its log and JSON metrics
to `ROOT/results`, and runs both the saxpy binary and its `--cache-only` mode.
It never reports a compiler crash or missing executable as 0/0. It does not use
`--bundle`. Native JLL artifacts must remain installed in the shared depot on
this machine. Keep one build directory and small logs; scratch is disposable.

The checked-in 2,276-byte `saxpy.spv` is read and validated at image-build time,
not at runtime. The binary can run from a different directory with
`POCL_AOT_FIXTURES` pointing to a nonexistent path. It checks 513 Float32 results
(including a partial workgroup), a zero Julia kernel-compilation counter, and
three typed misses before OpenCL device access. The constructor's statically
chosen KA workgroup type is kept visible to the trim verifier.

To recapture after changing kernel source, compiler pins or ABI:

```sh
julia +1.13 --startup-file=no --project="$ROOT/jit-env" app/pocl-aot/capture.jl
```

This runs GPUCompiler with an explicitly selected POCL CPU and SPIR-V validation,
rejects RNG kernels, and saves the entry, signature, options, versions, device
and SHA-256 in `saxpy.toml`. Review the fixture diff and rerun all checks.

`test-jit.jl` covers the ordinary backend's Float32/Float64/Int32 saxpy, cache
reuse, GPUArrays broadcast, reduction and shared memory. Registry tests check
exact misses and malformed IL without OpenCL initialization. Context tests
check handle ownership/reuse, source-policy rejection, bounded OOM retries and
native build-log preservation. Native compiler diagnostics from the deliberately
invalid source in that final test are expected.
