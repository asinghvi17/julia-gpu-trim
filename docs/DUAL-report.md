# Dual-vendor safe-trim report

## Review fixes and current validation contract

Review-fix work starts at verified HEAD `a258b6f3` (PR #4's dual-vendor
baseline). Older measurements below record the masked workaround; the root
cause is now fixed in the package and preferences. DUAL-01 returns false from
sealed `functional()` during `jl_generating_output`, before opening HIP.
`OncePerProcess` discards that build-time result. Setup also lists AK's
`AMDGPUExt` UUID in `[extras]` and disables its `precompile_workload`, mirroring
the CUDA extension. This prevents AK from creating serialized `MEMORY_POOLS`,
`CONTEXTS`, `ALL_DEVICES`/`DEFAULT_DEVICE`, `STREAM_POOLS` and `MEMORY_STATS`.
The stale `hipMemPool_t` in the original image explains the runtime
`hipMemPoolGetAttribute` / `hipErrorInvalidValue` failure. Build masks remain
an additional precaution. Setup explicitly pins AcceleratedKernels **0.5.14**,
Preferences **1.6.1** and KernelInterface **0.4.7**. The patch count is eight
CUT + AMD patches, then DUAL-01 = nine.

Selection checks NVIDIA ordinal zero against the sm_86 cubin's same-major rule
(**major 8, capability >= 8.6**), then AMD ordinal zero for base `gcnArchName`
**gfx1200** (HIP feature suffixes are allowed). DUAL-01 queries the versioned
HIP property ABI directly without populating device/context/pool globals.
NVIDIA selection never loads HIP. If neither is compatible, exit is zero,
stderr is empty, and current exact stdout is:

```text
no compatible NVIDIA device (requires major 8, capability >= 8.6)
no compatible AMD device (requires gfx1200)
```

For AMD execution the first line is the NVIDIA fallback line above, followed by
`backend: AMD gfx1200` and the unchanged AMD PASS line. Older output quoted below
is historical. Kernel/check failures still return nonzero (1–11).

**Visibility caveat:** HIP honors `CUDA_VISIBLE_DEVICES` when
`HIP_VISIBLE_DEVICES` is unset. This is provider behavior, potentially also in
system ROCm. The committed `tests/run.py --vendor amd` replaces the old heredoc.
It clears inherited masks/fault injection, sets CUDA/HIP/ROCR explicitly per
normal case, and requires exact stdout. Only its dedicated inheritance case
intentionally leaves HIP and ROCR unset.

### Required homebox revalidation after these fixes

Run sequentially from the repository root with `julia +1.13` from PATH and the
shared default depot. Keep one precompile/build active and at least 6 GiB
available memory; the build script enforces that gate. Use a fresh source root.
Capture is unnecessary: the 12 images did not change. Use the quiet real
artifact HIP provider for **both** builds and runtime suites. Never put the
fake test provider on a build library path.

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no app/dual-vendor/setup.jl "$TMPDIR/dual-review-source"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no --project="$TMPDIR/dual-review-source/environment" -e 'using ROCm_Runtime; write(joinpath(ENV["TMPDIR"], "hip-provider.txt"), string(ROCm_Runtime.libamdhip64))'
HIP_LIBDIR=$(dirname "$(cat "$TMPDIR/hip-provider.txt")")
export LD_LIBRARY_PATH="$HIP_LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES="" HIP_VISIBLE_DEVICES=0 ROCR_VISIBLE_DEVICES=0 julia +1.13 --startup-file=no --project="$TMPDIR/dual-review-source/environment" -e 'using AMDGPU; println(AMDGPU.device()); println("HIP runtime: ", AMDGPU.HIP.runtime_version())'
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project="$TMPDIR/dual-review-source/environment" app/dual-vendor/test-cache.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project="$TMPDIR/dual-review-source/environment" -e 'using AMDGPU; include("tools/lifecycle.jl")'
env PROJECT="$TMPDIR/dual-review-source/environment" bash app/dual-vendor/build.sh
cc -shared -fPIC -o "$TMPDIR/hide-drivers.so" app/dual-vendor/tests/hide-drivers.c -ldl
mkdir -p "$TMPDIR/hip-probe"
cc -shared -fPIC -o "$TMPDIR/hip-probe/libamdhip64.so.7" app/dual-vendor/tests/probe-hip.c
python3 app/dual-vendor/tests/run.py "$TMPDIR/dual-build/dual-gpu" "$TMPDIR/hide-drivers.so" "$TMPDIR/dual-runs-amd.json" --vendor amd --hip-provider "$(cat "$TMPDIR/hip-provider.txt")" --hip-probe-dir "$TMPDIR/hip-probe"
env PROJECT="$TMPDIR/dual-review-source/environment" DUAL_BUILD_MASK_GPUS=0 BUILD_ROOT="$TMPDIR/dual-build-no-mask" LOG_ROOT="$TMPDIR/dual-logs-no-mask" bash app/dual-vendor/build.sh
python3 app/dual-vendor/tests/run.py "$TMPDIR/dual-build-no-mask/dual-gpu" "$TMPDIR/hide-drivers.so" "$TMPDIR/dual-runs-amd-no-mask.json" --vendor amd --hip-provider "$(cat "$TMPDIR/hip-provider.txt")" --hip-probe-dir "$TMPDIR/hip-probe"
stat -c '%n %s bytes' "$TMPDIR/dual-build/dual-gpu" "$TMPDIR/dual-build-no-mask/dual-gpu"
sha256sum "$TMPDIR/dual-build/dual-gpu" "$TMPDIR/dual-build-no-mask/dual-gpu"
readelf -d "$TMPDIR/dual-build-no-mask/dual-gpu"
ldd "$TMPDIR/dual-build-no-mask/dual-gpu"
```

Require both builds to exit zero with 0 trim errors / 0 trim warnings and no
native-handle/workload diagnostics. `DUAL_BUILD_MASK_GPUS=0` explicitly unsets
all three masks, proving the package/prefs fix with AMD visible. Require all
six AMD harness cases to pass on **each** executable, including real kernels,
allocations/lifecycle, simulated architecture rejection, hidden devices,
missing drivers, HIP mask inheritance and fake gfx1100 rejection. Require
test-cache and 553 lifecycle assertions to pass; the lifecycle mock cleanup
diagnostic is intentional. Record provider version, sizes/hashes and native
dependencies. Retain scratch below 1 GiB; commit no binaries or bundles.

### NVIDIA validation of the review fixes

Validated on 2026-11-30 from baseline
`a258b6f3c104331abd664a2ae62f688953bb2409`; the tested implementation and harness
are committed at `aef245dd62d0a4c08ede6ddda316340aafe23c77` (this report is a
subsequent documentation commit). Julia **1.13.3** via `julia +1.13`, two
**RTX A5000 (sm_86)** devices, NVIDIA driver **615.71.09**, shared default depot.
Setup applied all nine patches cleanly and resolved the explicit dependency
pins. Both AK extension workload preferences were queried through Preferences
by UUID and returned false.

The shipped `build.sh` ran once with its default masks and once with
`DUAL_BUILD_MASK_GPUS=0`, using separate build/log directories. Both serial,
non-bundled `--experimental --trim=safe` builds exited **0** at **0 trim errors /
0 trim warnings**. Neither log contained warnings, errors or cache-miss/native
handle diagnostics. The unmasked build proves NVIDIA build/run remains sound
with GPUs visible; it does **not** validate real AMD allocations on this host.

Each executable passed all **seven** native harness cases, with exact stdout,
exit **0** and empty stderr:

| Case | Evidence |
|---|---|
| NVIDIA ordinal 0 | Full kernel, errors, typed cache miss and lifecycle PASS |
| NVIDIA ordinal 1 | Same PASS on the second A5000 |
| Simulated unsupported NVIDIA | Clean fallback / no compatible GPU |
| All three visibility masks `-1` | Clean no compatible GPU |
| Drivers denied by shim, masks explicitly `0` | Clean no compatible GPU |
| NVIDIA with fake HIP available | NVIDIA PASS; HIP library not even loaded (empty trace) |
| Rejected NVIDIA, fake HIP gfx1100 | Trace `loaded/init/count/properties`; clean architecture rejection |

The hidden-device `test-cache.jl` passed all enrolled-image, typed-miss and
NVIDIA architecture boundary checks (8.0/8.6/8.9/9.0/7.5), with all AMD device,
context, stream, pool and memory-stat globals empty. The ordinary-Julia lifecycle
regression passed **553 assertions** (12 + 11 + 8 + 10 + 505 + 7); its intentional
mock cleanup-failure diagnostic is separate from native stderr. The fake HIP
`tests/probe.jl` also accepted `gfx1200` and `gfx1200:sramecc+:xnack-`, rejected
the lookalike `gfx12000`, and verified those globals stayed empty.

| Build | Bytes | SHA-256 |
|---|---:|---|
| Default masks | 19,495,840 | `6fd7f3cc0e63dc559442825590ea790014c34435f6157dabbabd1a00981f2c44` |
| No masks | 19,495,928 | `b44344b9655dd436ac14b0e74e911d3cb551039e9568c0fee89c6608f118368c` |

No byte-for-byte reproducibility is claimed. `readelf -d` on the unmasked
executable reports only `libjulia.so.1.13`, `libjulia-internal.so.1.13`, `libm.so.6`
and `libc.so.6` as `NEEDED`, with Julia 1.13.3 runtime RUNPATHs. `ldd` found no
missing dependencies. `bash -n` and strict C shim compilation passed. Retained
task scratch measured **61 MiB**. No executable, library, bundle or generated
image was committed. Actual AMD execution after these fixes remains the
homebox follow-up specified above.

NVIDIA reproduction uses the same setup/cache/lifecycle commands as above with
source root `$TMPDIR/dual-final`; omit the real HIP provider setup. The build
and suite commands used here were:

```sh
env PROJECT="$TMPDIR/dual-final/environment" bash app/dual-vendor/build.sh
python3 app/dual-vendor/tests/run.py "$TMPDIR/dual-build/dual-gpu" "$TMPDIR/hide-drivers.so" "$TMPDIR/dual-runs.json" --hip-probe-dir "$TMPDIR/hip-probe"
env PROJECT="$TMPDIR/dual-final/environment" DUAL_BUILD_MASK_GPUS=0 BUILD_ROOT="$TMPDIR/dual-build-no-mask" LOG_ROOT="$TMPDIR/dual-logs-no-mask" bash app/dual-vendor/build.sh
python3 app/dual-vendor/tests/run.py "$TMPDIR/dual-build-no-mask/dual-gpu" "$TMPDIR/hide-drivers.so" "$TMPDIR/dual-runs-no-mask.json" --hip-probe-dir "$TMPDIR/hip-probe"
```

## Omniverse NVIDIA validation (restored handoff)

This section restores the essentials supplied by the operator from the dropped
report commit, which also contained a binary. These NVIDIA measurements are from
omniverse, not a rerun on homebox. The source baseline is `58d8279`.

The executable embeds sm_86 cubins and offline-generated gfx1200 hsacos, selects
NVIDIA first, then AMD, and exits zero if neither device is available. No runtime
GPU compilation or artifact bundle is required by the enrolled kernel paths.
The non-bundled executable still needs compatible Julia and native GPU libraries.

Omniverse used Julia **1.13.3**. The final JuliaC build exited zero with **0 trim
errors / 0 trim warnings**. The initial 8/0 verifier result was resolved with
`Core.println`, a constant concrete KA launch object, and String narrowing.
`CUDACoreExt` is listed by UUID under `[extras]` so `precompile_workload=false`
applies. The binary measured **19,471,832 bytes**, SHA-256:

```text
ae514c981e1f303e76df7371d8c3afa227e4af46b3f219bce1dd9390cfa2b5fc
```

Each RTX A5000 (`CUDA_VISIBLE_DEVICES=0`, then `1`) exited zero with empty stderr:

```text
backend: NVIDIA sm_86
NVIDIA: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS
```

CUDA checks exact CPU reference arithmetic for lengths 1, 256, 513 and 4099,
with saxpy/broadcast coefficients 2 and -1. The AMD lane checks length-257 exact
arithmetic. CUDA-hidden and driver-unavailable runs exited cleanly with no GPU.
The ordinary-Julia lifecycle regression passed **553 assertions**; its mock
release-failure diagnostic is intentional.

## Original homebox handoff (historical)

These commands record the original workflow. For current source, use the
required homebox revalidation section above, including the unmasked build.

Run from the repository root, sequentially, with the shared default Julia depot
and one build/precompile at a time. Use `julia +1.13` from PATH; if absent, use
the operator-provided literal Julia 1.13.4 binary path. On homebox skip
`nvidia-smi`. Wait for at least 6 GiB available memory before building. No
`--bundle` output is needed or retained.

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no app/dual-vendor/setup.jl "$TMPDIR/dual-source"
# Optional: images are already committed, so capture can be skipped.
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project="$TMPDIR/dual-source/jit-env" app/dual-vendor/capture.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project="$TMPDIR/dual-source/environment" app/dual-vendor/test-cache.jl
env PROJECT="$TMPDIR/dual-source/environment" bash app/dual-vendor/build.sh
cc -shared -fPIC -o "$TMPDIR/hide-drivers.so" app/dual-vendor/tests/hide-drivers.c -ldl
python3 app/dual-vendor/tests/run.py "$TMPDIR/dual-build/dual-gpu" "$TMPDIR/hide-drivers.so" "$TMPDIR/dual-runs.json"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no --project="$TMPDIR/dual-source/environment" -e 'using AMDGPU; include("tools/lifecycle.jl")'
stat "$TMPDIR/dual-build/dual-gpu"
sha256sum "$TMPDIR/dual-build/dual-gpu"
readelf -d "$TMPDIR/dual-build/dual-gpu"
ldd "$TMPDIR/dual-build/dual-gpu"
```

`build.sh` invokes JuliaC with `--output-exe dual-gpu --experimental --trim=safe`
and the sealed environment, in `$TMPDIR/dual-build`. For current homebox runs use
the complete commands above and `tests/run.py --vendor amd`.

The compile-time HIP preference is `sealed_hip_library="libamdhip64.so.7"`.
Prepend `dirname(ROCm_Runtime.libamdhip64)` to `LD_LIBRARY_PATH` to select the
quiet artifact provider. Earlier AMD validation used artifact HIP **7.17.26434**
without stderr. System HIP **7.1.52801** computed correctly but emitted native
shutdown-signal warnings; that is not a clean runtime pass.

HIP honors CUDA_VISIBLE_DEVICES when HIP_VISIBLE_DEVICES is unset. Hide CUDA
with `CUDA_VISIBLE_DEVICES=""` and explicitly select AMD with
`HIP_VISIBLE_DEVICES=0 ROCR_VISIBLE_DEVICES=0`. The original validation required
exit zero, empty stderr, and this historical output:

```text
no NVIDIA device
backend: AMD gfx1200
AMD: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS
```

`no AMD device` means the probe failed closed, not successful AMD execution.
With AMD hidden too (`HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1`), or with
the driver-hiding shim, require exit zero, empty stderr, and:

```text
no NVIDIA device
no AMD device
```

Never commit executables or `outputs/`; record binary sizes and hashes instead.

## Homebox AMD validation

Validated on 2026-11-30 on **AMD Radeon RX 9060 XT, gfx1200**, Linux
7.0.0-42-generic. Julia is **1.13.4**, rather than omniverse's 1.13.3. `julia`
was absent from PATH, so commands used the supplied literal executable:
`/home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia`.
No pin required Julia 1.13.3. The shared default depot was used throughout;
`JULIA_DEPOT_PATH` was never set. No install, bundle, recapture or binary commit
was needed. Retained task scratch measured **49 MiB**, below 1 GiB.

Setup pinned AMDGPU 2.13.1, CUDA/CUDACore 6.5.1, GPUCompiler 2.25.0,
GPUArrays 12.3.0, GPUToolbox 3.7.0, KernelAbstractions 0.10.9, LLVM.jl 10.8.1,
JuliaC 0.3.12, ROCm_Runtime 10.2.1, ROCm_Runtime_Discovery 0.1.0,
AMDGPU_LLVM_Backend_jll 23.1.6+1, CEnum 1.0.0 and CompilerCaching 0.4.5.
AcceleratedKernels resolved to 0.5.14. All nine patches applied cleanly.
The committed 3 CUDA images and 9 AMD images were used unchanged.

### Build failure and minimal fix

The initial build exited zero at **0 trim errors / 0 trim warnings**, but was
built with AMD visible. AcceleratedKernels' `AMDGPUExt` precompile workload
called the sealed `AMDGPU.functional()`, created ROCArray/pool state, then
attempted an unenrolled reduction kernel. The build log contained
`AOT kernel cache miss; runtime GPU compilation is disabled`, an unclosed-module
warning, and SharedSignalPool warnings (2 and 77 signals). These are build-time
diagnostics, distinct from trim verifier counts.

That executable printed `no NVIDIA device` and `backend: AMD gfx1200`, then
exited 1 on its first allocation: `hipMemPoolGetAttribute` returned
`hipErrorInvalidValue` while `maybe_collect` queried reserved memory. This is
consistent with process-specific pool state being retained during image
construction. Rebuilding with both vendors hidden eliminated the workload,
the diagnostics and the runtime failure.

The initial workaround changed only `app/dual-vendor/build.sh`: export
`CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1` before
JuliaC starts. The kernels and package patches were unchanged at that point;
the later package/prefs root-cause fix is described above.
`bash -n app/dual-vendor/build.sh` passed.

The final non-bundled `--experimental --trim=safe` build exited **0**, with
**0 trim errors / 0 trim warnings** and no other warning/error diagnostics in
the build log. Both builds were serial, capped by `timeout 40m`; available
memory was checked before each (19,939,840 KiB at preflight, 20,590,696 KiB
before the initial build, 20,288,816 KiB before the final build).

| Binary | Julia | Bytes | Trim errors / warnings |
|---|---|---:|---:|
| Omniverse reference | 1.13.3 | 19,471,832 | 0 / 0 |
| Homebox final | 1.13.4 | **19,410,184** | **0 / 0** |

Homebox final SHA-256:

```text
7abbdd59e6e4ace8e44301d9b7296c47e61901887f3ba7b51a3a35de957b87ba
```

This is 61,648 bytes smaller than the recorded omniverse binary; no byte-for-byte
reproducibility is claimed across Julia versions and source/environment paths.

### Provider, native execution and lifecycle

The provider is **artifact ROCm_Runtime 10.2.1 / HIP 7.17.26434**, selected by
prepending the directory reported by `ROCm_Runtime.libamdhip64` to
`LD_LIBRARY_PATH`. `AMDGPU.HIP.runtime_version()` returned `7.17.26434`, and
`AMDGPU.device()` printed:

```text
HIPDevice(id=1, name=AMD Radeon RX 9060 XT, gcn_arch=gfx1200)
```

A separate native run with `LD_DEBUG=libs` and `LD_DEBUG_OUTPUT` directed to a
scratch file confirmed both HIP and HSA were initialized and finalized from
artifact `2ec94ccb07ce2142dcc1208201a53697f0bdd7df`, including
`libamdhip64.so.7` resolving to `libamdhip64.so.7.17.26434-0000000`.
That run also exited zero with empty stderr. System HIP 7.1.52801 was not used
for the final validation; its earlier shutdown warning remains documented above.

Every case below ran as a fresh native process with a 120-second timeout and
exact stdout matching. All exited **0** with **zero stderr bytes**.

| Case | Visibility / loader override | Result |
|---|---|---|
| Real probes, default visibility | CUDA/HIP/ROCR masks unset | AMD PASS |
| CUDA hidden, AMD explicitly selected | `CUDA_VISIBLE_DEVICES="" HIP_VISIBLE_DEVICES=0` | AMD PASS |
| Empty CUDA mask inherited by HIP | `CUDA_VISIBLE_DEVICES=""`, HIP/ROCR masks unset | Clean no GPU |
| AMD hidden | `CUDA_VISIBLE_DEVICES="" HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1` | Clean no GPU |
| Drivers unavailable | `LD_PRELOAD` of the supplied hide-drivers shim; masks unset | Clean no GPU |

AMD PASS stdout was exactly the three lines specified in the handoff. Clean no
GPU stdout was exactly `no NVIDIA device` followed by `no AMD device`. The CUDA
probe therefore failed closed quietly even with its visibility mask **unset**;
there were no `/dev/nvidia*` nodes and no `/proc/driver/nvidia/version`.

**Visibility detail:** artifact HIP inherits the empty CUDA mask when
`HIP_VISIBLE_DEVICES` is unset. Consequently the handoff command with only
`CUDA_VISIBLE_DEVICES=""` hides AMD too on this box. Explicit
`HIP_VISIBLE_DEVICES=0` is required for the CUDA-hidden/AMD-visible case. This
does not change the executable's backend-selection policy.

The native AMD PASS checks cover length-257 vadd, KA saxpy and broadcast with
exact CPU equality; typed cache miss; invalid launch and HIP error formatting;
an abandoned allocation whose GC increases the free counter; and vadd on a
temporary HIP stream followed by GC and synchronization.

The additional ordinary-Julia `tools/lifecycle.jl` run with `runtime_codegen=false`
passed **553 assertions** (12 + 11 + 8 + 10 + 505 + 7), matching omniverse.
Its intentional `Failed to release a GPU resource; keeping it alive` / `mock
cleanup failure` stderr diagnostic is separate from native executable stderr.
The hidden-device cache regression also passed:

```text
12 images registered; both typed cache misses PASS; no GPU contexts created
```

### Arithmetic comparison with NVIDIA

The restored NVIDIA report records PASS summaries rather than raw arrays.
Both native lanes assert exact CPU equality for the same three operations, but
use different inputs: the native AMD lane uses length 257 with
`x[i]=Float32(mod(i,17))`, `y[i]=Float32(mod(i,11))`, coefficient 2; NVIDIA uses
lengths 1/256/513/4099 with `x[i]=Float32(i)/4`,
`y[i]=Float32(n-i+1)/2`, coefficients 2 and -1. Native AMD's reference values at
indices 1/17/257 are vadd **2/6/6** and saxpy/broadcast **3/6/8**.

To compare identical inputs as well, a supplementary **ordinary-Julia host**
run registered the same committed AMD images, asserted
`GPUCompiler.RUNTIME_CODEGEN == false`, and launched vadd, KA and broadcast for
every NVIDIA length and coefficient. Every output element matched the CPU
references asserted by the recorded NVIDIA runs; KA and broadcast also matched
each other exactly. It exited zero with empty stderr. These supplemental
lengths are not additional checks inside the native executable.

| n | Vadd (first, last) | KA = broadcast, a=2 (first, last) | KA = broadcast, a=-1 (first, last) |
|---:|---|---|---|
| 1 | (0.75, 0.75) | (1, 1) | (0.25, 0.25) |
| 256 | (128.25, 64.5) | (128.5, 128.5) | (127.75, -63.5) |
| 513 | (256.75, 128.75) | (257, 257) | (256.25, -127.75) |
| 4099 | (2049.75, 1025.25) | (2050, 2050) | (2049.25, -1024.25) |

### Reproduction commands on homebox

Run sequentially from the repository root. Setup and cache checks used the
literal Julia 1.13.4 path below. Capture was skipped. The direct JuliaC command
is the build script's command with the PATH-independent executable and the
corrected hidden-device environment; it writes no bundle.

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 /home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia --startup-file=no app/dual-vendor/setup.jl "$TMPDIR/dual-source"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 /home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia --startup-file=no --project="$TMPDIR/dual-source/environment" app/dual-vendor/test-cache.jl
awk '/MemAvailable:/ {print}' /proc/meminfo
mkdir -p "$TMPDIR/dual-build" "$TMPDIR/dual-logs"
DUAL_REPO="$PWD"
cd "$TMPDIR/dual-build"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_NUM_THREADS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 timeout 40m /home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia --startup-file=no --project="$TMPDIR/dual-source/environment" -e 'using JuliaC; JuliaC.main(ARGS)' -- --output-exe dual-gpu --experimental --trim=safe --project "$TMPDIR/dual-source/environment" "$DUAL_REPO/app/dual-vendor/dual.jl" > "$TMPDIR/dual-logs/build.log" 2>&1
build_exit=$?
cd "$DUAL_REPO"
python3 amd/app/summarize.py "$TMPDIR/dual-logs/build.log" "$TMPDIR/dual-build/dual-gpu" "$build_exit" "$TMPDIR/dual-logs/build-results.txt"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 /home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia --startup-file=no --project="$TMPDIR/dual-source/environment" -e 'using ROCm_Runtime; write(joinpath(ENV["TMPDIR"], "hip-provider.txt"), string(ROCm_Runtime.libamdhip64))'
cc -shared -fPIC -o "$TMPDIR/hide-drivers.so" app/dual-vendor/tests/hide-drivers.c -ldl
```

The native AMD test is now committed in `tests/run.py` (including exact stdout
and cleared inherited visibility). Use the current suite instead of the former
inline harness:

```sh
python3 app/dual-vendor/tests/run.py "$TMPDIR/dual-build/dual-gpu" "$TMPDIR/hide-drivers.so" "$TMPDIR/dual-runs-amd.json" --vendor amd --hip-provider "$(cat "$TMPDIR/hip-provider.txt")"
```

For the ordinary-Julia lifecycle/device/comparison probes, use the same provider
directory in `LD_LIBRARY_PATH`. The lifecycle command from the handoff was run
with all three visibility masks `-1`; the device query and arithmetic comparison
were run with AMD visible. Equivalent commands with the fallback Julia path:

```sh
HIP_LIBDIR=$(dirname "$(cat "$TMPDIR/hip-provider.txt")")
export LD_LIBRARY_PATH="$HIP_LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 /home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia --startup-file=no --project="$TMPDIR/dual-source/environment" -e 'using AMDGPU; include("tools/lifecycle.jl")'
env -u CUDA_VISIBLE_DEVICES -u ROCR_VISIBLE_DEVICES JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 HIP_VISIBLE_DEVICES=0 /home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia --startup-file=no --project="$TMPDIR/dual-source/environment" -e 'using AMDGPU; println(AMDGPU.device()); println("HIP runtime: ", AMDGPU.HIP.runtime_version())'
```

The comparison script was:

```julia
include(joinpath(ENV["DUAL_REPO"], "app/dual-vendor/lanes.jl"))
include(joinpath(ENV["DUAL_REPO"], "app/dual-vendor/register.jl"))
using .AmdLane, AMDGPU, KernelAbstractions, GPUCompiler
@assert !GPUCompiler.RUNTIME_CODEGEN
for n in (1, 256, 513, 4099)
    x = Float32.(1:n) ./ 4f0
    y = Float32.(n:-1:1) ./ 2f0
    dx, dy, dz = ROCArray(x), ROCArray(y), ROCArray{Float32}(undef, n)
    AMDGPU.@roc groupsize=64 gridsize=cld(n,64) AmdLane.vadd!(dz, dx, dy, n)
    z = Array(dz)
    @assert z == x + y
    println("n=", n, " vadd(first,last)=", (first(z), last(z)))
    for a in (2f0, -1f0)
        copyto!(dy, y)
        AmdLane.saxpy!(ROCBackend(), 64)(dy, a, dx; ndrange=n)
        ka = Array(dy)
        @assert ka == a .* x .+ y
        copyto!(dy, y)
        dy .= a .* dx .+ dy
        bc = Array(dy)
        @assert bc == ka
        println("  a=", a, " KA=broadcast(first,last)=", (first(ka), last(ka)))
    end
    AMDGPU.unsafe_free!(dz)
    AMDGPU.unsafe_free!(dy)
    AMDGPU.unsafe_free!(dx)
end
println("AMD enrolled hsacos match NVIDIA CPU references; runtime_codegen=false")
```

Save this under task scratch and run with `DUAL_REPO` set to the repository root,
`HIP_VISIBLE_DEVICES=0`, the artifact library directory in `LD_LIBRARY_PATH`,
and Julia 1.13.4 `--startup-file=no --project="$TMPDIR/dual-source/environment"`.

```sh
env -u CUDA_VISIBLE_DEVICES -u ROCR_VISIBLE_DEVICES JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 DUAL_REPO="$PWD" HIP_VISIBLE_DEVICES=0 /home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia --startup-file=no --project="$TMPDIR/dual-source/environment" "$TMPDIR/compare-amd.jl"
```

`stat`, `sha256sum`, `readelf -d` and `ldd` were checked on the final executable.
`readelf` reports `NEEDED`: `libjulia.so.1.13`, `libjulia-internal.so.1.13`,
`libm.so.6`, `libc.so.6`. Its RUNPATH contains the supplied Julia 1.13.4
installation's `lib` and `lib/julia` directories. `ldd` resolves those libraries
and libdl, libpthread, libunwind, librt, libz, libzstd, libatomic and the ELF loader,
with none missing. HIP/HSA are dynamically opened and were checked by the loader
trace, not by the executable's static `NEEDED` list. This remains a non-bundled,
host-library-dependent executable, not a relocation claim.

## NVIDIA re-run after build.sh visibility fix

Validated on 2026-11-30 from verified source HEAD
`f8e4da6f20cb3ffcd524fa38c3cb6a2ccd4eb2b9`, using **Julia 1.13.3** via
`julia +1.13` and two **NVIDIA RTX A5000 (sm_86)** devices, driver **615.71.09**.
The handoff's setup, hidden-device `test-cache.jl`, unchanged `build.sh`, shim
compilation and `tests/run.py` commands above were run sequentially with the
shared default depot. Capture was skipped; committed images were unchanged.
Available memory at preflight was **25,854,852 KiB**; the build script also
enforced its 6 GiB gate. Retained task scratch measured **31 MiB**.

All nine patches applied cleanly. The cache regression reported
`12 images registered; both typed cache misses PASS; no GPU contexts created`.
With `build.sh` exporting all three visibility masks as `-1`, the non-bundled
safe-trim build exited **0**, with **0 trim errors / 0 trim warnings** and no
other warning/error diagnostics in the build log. No further source fix was
needed.

| Native case | Exit | stderr | Exact stdout |
|---|---:|---|---|
| `CUDA_VISIBLE_DEVICES=0` | 0 | empty | NVIDIA PASS below |
| `CUDA_VISIBLE_DEVICES=1` | 0 | empty | NVIDIA PASS below |
| `CUDA_VISIBLE_DEVICES=""` | 0 | empty | `no NVIDIA device` then `no AMD device` |
| Drivers unavailable via `hide-drivers.so` | 0 | empty | `no NVIDIA device` then `no AMD device` |

Both A5000 runs produced exactly:

```text
backend: NVIDIA sm_86
NVIDIA: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS
```

All outputs ended with a newline. In addition to `run.py`'s substring checks,
the saved JSON was checked for exact complete stdout equality, exit zero and
empty stderr in all four cases. The hidden-device ordinary-Julia lifecycle
regression passed **553 assertions**, with its intentional mock cleanup-failure
diagnostic, separately from native stderr.

The executable measured **19,476,576 bytes**, SHA-256:

```text
bea149bfaa6fa369fd11e01941a31918e7eb4a07dc5a7d2f27f6a931f1bd2062
```

`readelf -d` confirmed the same four `NEEDED` libraries as above, with Julia
1.13.3 RUNPATHs; `ldd` found no missing libraries. No binary, bundle or
`outputs/` was added to git.

## Homebox AMD revalidation after review fixes

Validated on 2026-11-30 from verified source HEAD
`bd508b76885b1eafb676f0557518b1a30409a0a1`, on **AMD Radeon RX 9060 XT
(gfx1200)** with **Julia 1.13.4**, using the shared default depot. The required
homebox commands above were followed sequentially with a fresh
`$TMPDIR/dual-review-source`; capture was skipped and all 12 committed images
were unchanged. All nine patches applied cleanly. The specified dependency
pins resolved, including AcceleratedKernels 0.5.14, Preferences 1.6.1 and
KernelInterface 0.4.7. Querying both AK extension UUIDs through Preferences
confirmed `precompile_workload=false` for `AMDGPUExt` and `CUDACoreExt`.

### PATH-independent build invocation

`julia` was absent from PATH. Inspection found that the shipped `build.sh`
hardcoded `julia +1.13`, preventing the documented fallback executable from
being used through the script. The only code change adds an optional `JULIA`
executable override; the default remains `julia +1.13`. Both builds used the
script itself, without a launcher wrapper or direct JuliaC substitution:

```sh
env JULIA=/home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia PROJECT="$TMPDIR/dual-review-source/environment" bash app/dual-vendor/build.sh
env JULIA=/home/factory/.julia/juliaup/julia-1.13.4+0.x64.linux.gnu/bin/julia PROJECT="$TMPDIR/dual-review-source/environment" DUAL_BUILD_MASK_GPUS=0 BUILD_ROOT="$TMPDIR/dual-build-no-mask" LOG_ROOT="$TMPDIR/dual-logs-no-mask" bash app/dual-vendor/build.sh
```

Both commands used the real artifact HIP provider directory prepended to
`LD_LIBRARY_PATH`, as prescribed above. All ordinary Julia commands likewise
used the supplied fallback executable without the juliaup `+1.13` argument.
`JULIA_DEPOT_PATH` was never set. Available memory at preflight was
**22,307,004 KiB**, and the script enforced its 6 GiB gate for each build.
Only one precompile/build ran at a time.

### Build and native results

Both non-bundled `--experimental --trim=safe` builds exited **0** with
**0 trim errors / 0 trim warnings**. Neither log contained workload/cache-miss,
native-handle, SharedSignalPool, warning or error diagnostics. The default
build performed serial package precompilation; the unmasked log contained only
`Compiling...` and its success line. `DUAL_BUILD_MASK_GPUS=0` unset CUDA, HIP
and ROCR masks with the real AMD GPU available. That executable passed real
allocations and kernels, revalidating the stale-HIP-state fix without masks.

The provider was **artifact ROCm_Runtime 10.2.1 / HIP 7.17.26434** (artifact
`2ec94ccb07ce2142dcc1208201a53697f0bdd7df`), obtained through
`ROCm_Runtime.libamdhip64`. The device query returned
`HIPDevice(id=1, name=AMD Radeon RX 9060 XT, gcn_arch=gfx1200)` and
`AMDGPU.HIP.runtime_version()` returned `7.17.26434`. The fake HIP provider was
used only by the dedicated runtime architecture test, never for building.

The committed `tests/run.py --vendor amd` with `--hip-provider` and
`--hip-probe-dir` passed all **six cases on each executable**. Every process
exited **0**, matched complete stdout exactly (including final newline), and
had **empty stderr**:

| Case | Both binaries |
|---|---|
| AMD visible, CUDA explicitly hidden | Real kernels, typed miss, errors and lifecycle PASS |
| Simulated unsupported AMD architecture | Clean no compatible GPU |
| Empty CUDA mask inherited by HIP | Clean no compatible GPU |
| All three masks `-1` | Clean no compatible GPU |
| Missing drivers via hide-drivers shim, masks `0` | Clean no compatible GPU |
| Fake HIP `gfx1100` | Clean rejection; exact `loaded/init/count/properties` trace |

An additional fresh-process check of **each** executable removed all three
visibility masks and vendor rejection overrides, selected the real artifact
provider, and asserted exit zero, exact AMD PASS stdout and empty stderr. This
exercised the actual CUDA probe with visibility unset: it failed closed quietly
and fell through to AMD. Successful AMD stdout was exactly:

```text
no compatible NVIDIA device (requires major 8, capability >= 8.6)
backend: AMD gfx1200
AMD: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS
```

Every no-compatible-GPU case printed exactly the two lines in the current
validation contract at the top of this report. No runtime/package fix was
needed beyond the build executable override.

The hidden-device cache test passed with
`12 images registered; both typed cache misses PASS; no GPU contexts created`.
The hidden-device ordinary-Julia lifecycle regression passed **553 assertions**
(12 + 11 + 8 + 10 + 505 + 7), with `runtime_codegen=false`. Its intentional
mock cleanup-failure diagnostic is separate from native executable stderr.

| Build | Bytes | SHA-256 |
|---|---:|---|
| Default masks | 19,421,488 | `6109a2d84017e61244d69792b8da7e9db3d6465e4ee02b17bf15eda359be02ad` |
| No masks | 19,427,688 | `75642f6674a8612711c6b7b73c9f3f7176e708b2072ff6075c159f42d76bc4c4` |

No byte-for-byte reproducibility is claimed. `readelf -d` on the unmasked
binary reports only `libjulia.so.1.13`, `libjulia-internal.so.1.13`, `libm.so.6`
and `libc.so.6` as `NEEDED`, with Julia 1.13.4 runtime RUNPATHs. `ldd` resolved
all dependencies with none missing. `bash -n app/dual-vendor/build.sh` passed.
Retained scratch measured **49 MiB**, below 1 GiB. No binary, bundle, generated
image or test artifact was committed.
