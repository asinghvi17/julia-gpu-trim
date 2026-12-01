# Trim-safe CUDA / KA programs

These programs use CUDACore 6.5.1's supported CUDA array/kernel API, with CUDA as an alias,
and KA 0.10.9's normal CUDABackend. Exact Float32 vector kernels and the cleanup kinds
they need are enrolled before image generation; a request for anything else throws
`CUDACore.AOTCacheMiss` and never compiles. See `../docs/REPRODUCE.md` for the setup.

```sh
export PROJECT=work/environment BUILD_ROOT=work/build LOG_ROOT=work/logs
bash app/build.sh p2-all-local            # likewise p2-aot-local, p2-ka-local,
                                                  # p2-broadcast-local, p2-errors-local,
                                                  # p2-release-failure-local
CUDA_VISIBLE_DEVICES=0 bash app/run-gpu.sh work/build/p2-all-local/p2-all-local
```

Programs (`p2-<name>.jl` is the program, `p2-<name>-local.jl` adds the JLL stubs and the
shared depot's artifact directory for local execution, `p2-<name>-bundle.jl` the
relocatable bundle bootstrap):

- `p2-aot`: `@cuda` vadd kernel, H2D/D2D/D2H copies, lengths 1, 256, 513, 4099.
- `p2-ka`: a KernelAbstractions saxpy with a static workgroup size, two scalars.
- `p2-broadcast`: `y .= 2f0 .* x .+ y` through GPUArrays' broadcast kernel.
- `p2-all`: all three, then garbage collection and a wait for the periodic drainer.
- `p2-errors`: an unenrolled request fails before any context (`AOTCacheMiss`); an invalid
  launch (`threads=0`) is diagnosed like in the JIT (`ErrorException`, "Block dimensions …
  are not positive").
  With `--cache-only`, it exits after the miss check, before allocation or driver use.
- `p2-release-failure`: a resource whose cleanup throws is reported exactly once on stderr
  and kept alive. Needs no GPU.
- `negative-control`: a deliberately dynamic program; the verifier must report 2 errors.

Registration (`register-*.jl`) happens at build time, with no GPU: `CUDA.AOTImage(F, TT,
cubin)` takes the entry name from `GPUCompiler.mangle_sig` and the SM version from the
cubin's ELF header, and checks the entry is a symbol of the cubin. This three-argument
form remains supported with S8: without capture metadata it skips toolkit/driver-version
compatibility, but still checks device compute capability when the ELF flags give the SM.
Prefer the metadata form `CUDA.AOTImage(F, TT, cubin; toolkit, min_capability)`
(as used by `registered_image` in `register-image.jl`) to check both toolkit and GPU
requirements before loading. `CUDA.aot_signature(obj,
args; ndrange)` yields the `(f, tt, options)` a KA launch looks up; options are matched in
canonical order (sorted, without `name`). `register-resources.jl` enrolls the exact array
type the programs use. Build-time ABI assertions (16-byte `KernelState`, 32-byte device
vector) remain in `register-cache.jl`.

The cubins are sm_86 ELF images with zero relocations, captured on a CPU host with an
explicit target (`capture*.jl`, `runtime_codegen=true`) and assembled with the pinned
ptxas (`assemble.jl`). `*-meta.toml` records provenance; `SHA256SUMS` covers payloads and
metadata. The sealed runtime loads cubins, never PTX.

The sealed application stubs ten unused compiler/PoCL JLL initializers and LLVM's
build-only initializer (`stubs.jl`);
see [S8](../patches/S8-README.md) for the list and the explicit artifact-free bundle mode.
With S8, the runtime/compiler/NVPTX JLLs are omitted by CUDACore, and the driver package
uses the host driver without an artifact. Other kernels, broadcasts or element types need
new enrollment; this is not full CUDA umbrella enrollment.

CPU-runnable checks: `test-cache.jl`, `test-ka-cache.jl` (sealed environment), the
`p2-release-failure` binary. GPU checks for an ordinary Julia process: `check-*.jl`,
`validate-gpu.jl`, `validate-ka-gpu.jl`, `test-jit.jl`, `miss-gpu.jl`.
