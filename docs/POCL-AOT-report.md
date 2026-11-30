# POCL / OpenCL AOT phase 1 report

## Result

A KA Float32 saxpy using **OpenCL.jl's OpenCLBackend** builds with stock JuliaC
`--experimental --trim=safe` at **0 errors / 0 warnings**. The executable runs on
a POCL CPU and checks all 513 results, including a partial workgroup. Its
SPIR-V image is compiled beforehand and embedded in the executable. Runtime
Julia/GPUCompiler kernel compilations stay at zero. Unsupported callable,
argument tuple and options each throw `OpenCL.AOTCacheMiss` before OpenCL device
initialization, without creating native kernel handles or compiling.

This does not make KA's standalone `CPU()`/`POCLBackend` trim-safe. Its existing
445-error / 4-warning ratchet and sources are unchanged. POCL still performs
native SPIR-V-to-CPU compilation; eliminating that is outside phase 1.

## Environment and commands

The entire POCL CI job pins `julia +1.13` to **1.13.3**, matching the fixture and 445/4 baseline; a Julia version bump requires recapture with `capture.jl`.

Linux x86_64; Julia **1.13.3** through `julia +1.13`; JuliaC **0.3.12**;
OpenCL **1.0.0** (latest release verified against
[upstream releases](https://github.com/JuliaGPU/OpenCL.jl/releases));
GPUCompiler **2.25.0**, GPUArrays **12.3.0**, GPUToolbox **3.7.0**,
KernelAbstractions **0.10.9**, KernelInterface **0.4.7**, LLVM **10.8.1**,
SPIRVIntrinsics **1.6.1**, SPIRV_LLVM_Backend_jll **23.1.4+6**,
SPIRV_Tools_jll **2025.4.0+0**, pocl_jll **7.2.2+21**,
OpenCL_jll **2024.10.24+1**, LazyJLLWrappers **1.2.7**. The selected POCL
device was `cpu-haswell-Intel(R) Core(TM) Ultra 9 285K`.

All commands used the default shared depot; no `JULIA_DEPOT_PATH`, private
Julia installation, bundle output, OS install or upstream publication was used.
Precompilation and builds were serial, with more than 6 GiB available for each
build. Sources, native cache and build products lived under task scratch.

The initial setup and capture commands were:

```sh
julia +1.13 --startup-file=no app/pocl-aot/setup.jl "$TMPDIR/pocl-aot"
mkdir -p "$TMPDIR/pocl-aot/pocl-cache"
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
export POCL_CACHE_DIR="$TMPDIR/pocl-aot/pocl-cache"
export POCL_MAX_PTHREAD_COUNT=2
julia +1.13 --startup-file=no --project="$TMPDIR/pocl-aot/jit-env" app/pocl-aot/capture.jl
julia +1.13 --startup-file=no --project="$TMPDIR/pocl-aot/environment" app/pocl-aot/main.jl
python3 app/pocl-aot/build.py --root "$TMPDIR/pocl-aot" --label stage1
```

The first capture attempt found no POCL CPU because POCL could not create its
default cache directory. Setting `POCL_CACHE_DIR` to task scratch resolved it.
A subsequent capture-script parse error was corrected before saving the fixture.
Neither was a verifier result. Capture then produced **2,276 SPIR-V bytes**;
entry name, device, exact signature/options, versions and SHA-256 are retained in
`app/pocl-aot/saxpy.toml`. The constructor checks SPIR-V 1.4 framing, the Kernel
entry and Physical64/OpenCL memory model; capture additionally runs the real
SPIR-V validator. The fixture now records the actual compiler config's feature
bits, fp16/fp64 support, atomic operations, subgroup size and SPIR-V driver,
plus real compiler-package versions and `device_rng`. Registration rejects
different Julia/package versions before enrollment. The loader requires a
superset of the captured features and atomics, checks floating-point/subgroup
support, and queries `CL_DEVICE_IL_VERSION` for SPIR-V 1.4. Capture and image
construction reject the RNG hidden-state ABI unsupported in phase 1.

The build wrapper invokes:

```sh
timeout 40m julia +1.13 --startup-file=no --project="$ROOT/environment" \
  -e 'using JuliaC; JuliaC.main(ARGS)' -- --output-exe pocl-aot \
  --experimental --trim=safe --project "$ROOT/environment" \
  "$REPO/app/pocl-aot/main.jl"
```

## Verifier iterations

| Build | Errors | Warnings | Seconds | Change and finding |
| --- | ---: | ---: | ---: | --- |
| stage1 | 87 | 0 | 53.35 | AOT registry and ordinary OpenCL host path; untyped native driver list, lazy-library initialization, finalizers, mailbox fields and an uninferred KA constructor |
| stage2 | 93 | 0 | 34.24 | Typed finalizers/loader/waits and constant KA kernel type; the complete launch becomes reachable, exposing indirect memory registration and feature predicates |
| stage3 | 310 | 22 | 15.77 | Finite host dispatch and real SVM mailbox; aggressive inlining of recursive `Program.getproperty` expands unrelated binary/source queries and loses inference |
| stage4 | **0** | **0** | 15.19 | Typed IL build/kernel creation with real native build logs; sealed native wrappers inline the existing bounded OOM retries |
| stage5 | **0** | **0** | 15.99 | Physical64 validation, cached-handle source-policy rejection, single-device context check; remove unnecessary JIT `check` edit |
| Fresh release sources + exported patches | **0** | **0** | 65.09 | Exact CI phase; build succeeds, saxpy and cache-only binary modes both exit zero with unavailable runtime fixture paths |
| Review fixes, first trim check | 2 | 0 | 58.05 | New subgroup membership query retained a union and variable-length tuple; narrowed the requested size and collected advertised sizes as `Int` |
| Review fixes, final | **0** | **0** | 17.54 | Captured profile/version/RNG checks and shared native retry loop; both binary modes exit zero with unavailable runtime fixture paths |

Counts measure each iteration's reachable graph; stage1's uninferred launch
means its smaller count was not a nearly finished host runtime. These numbers
are also not a remeasurement of the old 445/4 standalone backend probe.
There are **no remaining trim roots** in the final phase-1 application.

Successful 0/0 rows are inferred from exit 0, an emitted executable and no
verifier summary: `juliac --trim=safe` prints no summary on success. They are
not counts parsed from a printed 0/0 line. Failed iterations use the printed
verifier summary.

## Validation

* Sealed Julia execution and both 0/0 binaries pass: 513 results correct, three
  typed misses and zero Julia kernel compilations. `--cache-only` exits zero.
  The fresh-source executable also passes with an empty POCL native cache and
  an unavailable fixture directory. Total retained scratch was about **69 MiB**.
* Registry tests: **19/19**, including exact callable/signature/options misses,
  canonical option order, no native handles, no OpenCL initialization, malformed
  IL and absent entry rejection, RNG ABI rejection and insufficient/absent IL
  version rejection.
* Context/error tests: **22/22**, including two independent contexts, reuse in
  each, rejecting OpenCL C policy on cached handles, two bounded OOM retries,
  immediate non-retryable error propagation and the actual native build log
  from an intentionally invalid OpenCL C program. An image requiring a real
  feature absent on the device is rejected with `OpenCL.AOTCapabilityError`,
  without handles or Julia kernel compilation. POCL's compiler diagnostics
  for that negative test are expected.
* Default JIT tests: **33/33**, over Float32, Float64 and Int32; ordinary KA
  saxpy and cache reuse, GPUArrays broadcast, reduction and shared memory.
  JIT `DataRef` retains its `Any` finalizer parameter. The shared native-wrapper
  tests cover explicit returns, unchecked calls and bounded retry exhaustion
  in both modes; JIT diagnostics respect redirected `stderr`.
* Review revalidation reran the original standalone KA CPU trim probe using
  the unchanged CUT environment: **445 errors / 4 warnings**, expected exit 1,
  exactly matching `ci/pocl/baseline.json`. The baseline and probe are unchanged.
* A fresh setup applies the exported patches to verified release trees and
  reproduces the validated OpenCL, OpenCL_jll and LazyJLLWrappers sources byte
  for byte. Review-validation scratch, including both environments, the fresh
  patch check and retained build logs, totals about **37 MiB**.
* A direct static element-type probe checks both nested Float16 detection and
  rejection of a nonexistent Float64 member; both assertions pass.

The fresh-source reproduction uses the exact new CI phase:

```sh
python3 ci/pocl/run.py aot --root "$TMPDIR/pocl-aot-ci"
```

It verifies pristine release hashes, applies all patches, runs the tests and
sealed Julia app, then builds and runs the executable and cache-only mode.
Registration in the CI test, app and build steps asserts the captured Julia
and compiler-package versions; upgrades require rerunning `capture.jl`.
The binary runs with `POCL_AOT_FIXTURES` set to a nonexistent directory, proving
that runtime fixture files are unnecessary. Build logs, JSON counts, executable
exit codes and short runtime logs are collected as CI results.

## Patch size and integration

| Patch | Inserted | Deleted |
| --- | ---: | ---: |
| OCL-01 OpenCL registry, IL validation/loading, KA helper | 199 | 0 |
| OCL-02 OpenCL sealed host graph | 175 | 53 |
| OCL-03 OpenCL_jll typed driver list, all release wrappers | 54 | 18 |
| OCL-04 LazyJLLWrappers eager-path preference | 1 | 1 |
| **Total new implementation** | **429** | **72** |

These counts exclude patch headers/context, app scripts, tests and docs. Shared
CUT-01/02/03/06 are reused unchanged; no additional GPUCompiler or KA patch is
needed. Setup leaves shared-depot package sources untouched. Native OpenCL,
POCL and transitive library initialization, library loading and callbacks remain
active; no JLL initializer is stubbed. The eager preference is opt-in and uses
LazyJLLWrappers' preexisting eager implementation.

The workflow adds a separate `aot` phase after the existing trim regression
gate, with its own patched sources and preferences. Neither `baseline.json`
nor the existing CPU probe is changed. The new gate requires exactly 0/0,
checks compiler failures independently, and runs the executable.

The native-wrapper macro now uses one inferable bounded retry loop around the
unchecked wrapper in every mode, without a GPUCompiler dependency or repeated
native-operation bodies. `Core.stderr` is used only in sealed mode. OCL-03 is
**not upstreamable as is; belongs in Yggdrasil OpenCL recipe `init_block`**:
the 18 autogenerated wrapper edits reproduce that recipe change locally.

The build wrapper waits at most five minutes for 6 GiB available memory, with
an explicit timeout error (`--memory-wait-seconds` can adjust the limit). A
simulated low-memory check with a zero-second limit confirms the failure path.
Device selection reports a clear missing-POCL-CPU error mentioning
`POCL_CACHE_DIR`.

## Phase 2

* Add handle-cache eviction/release: the current image retains native kernels
  and their contexts for the process lifetime, so many contexts can grow it.
* Remove the app's concrete KA Kernel-constructor workaround once ordinary
  `saxpy!(backend, 64)` preserves the statically chosen kernel type through
  safe trim; the app currently constructs `typeof(ENROLL_KERNEL)(backend, DESC.f)`.
* Enroll more signatures and launch modes, collectives, shared-memory and
  Float64/Int kernels, broadcast, and RNG's additional hidden arguments.
* Generalize sealed mailbox allocation beyond the phase-1 fine-grained SVM
  profile; retain explicit failure on unsupported profiles and test device
  exception delivery and cleanup failures in trimmed executables.
* Test concurrent/multitask launches, queue transfers, array aliases and native
  finalization under load. Phase 1 checks context ownership but is not a
  comprehensive concurrency/lifetime qualification.
* Extract the common method-based registry/options/miss contract from the three
  backend implementations if upstream design warrants it. Program loading,
  device profiles and argument ABI remain backend responsibilities.
* Add relocatable deployment of native JLL dependencies and empty-depot tests.
  The current executable uses native artifacts installed on its build machine.
* Implement the distinct standalone KA `CPU()` ABI if desired; its 445/4 probe
  remains an honest independent measure.
