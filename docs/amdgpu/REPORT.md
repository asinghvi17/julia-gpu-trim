# AMDGPU safe-trim report

All five requested programs build with `juliac --experimental --trim=safe` at
**0 errors / 0 warnings**, and their artifact-backed binaries pass on gfx1200 with
an empty depot and no stderr output. The delivered patch set changes 338 lines;
107 of those are the four unchanged vendor-neutral CUT patches.

## Scope and environment

Julia **1.13.4**, AMDGPU 2.13.1, GPUCompiler 2.25.0, GPUArrays 12.3.0,
GPUToolbox 3.7.0, KernelAbstractions 0.10.9, LLVM.jl 10.8.1 and JuliaC 0.3.12.
The external AMD backend is LLVM **23.1.6** (AMDGPU_LLVM_Backend_jll 23.1.6+1).
The GPU is an AMD Radeon RX 9060 XT, **gfx1200**. Packages were resolved from the
existing General registry using the shared depot; no task-local Julia, depot or
registry was installed. Every juliac build was serial and wrapped in `timeout 40m`
with `JULIA_NUM_PRECOMPILE_TASKS=1`.
The measured compatible resolution uses CEnum 1.0.0 and CompilerCaching 0.4.5;
setup pins these too, avoiding a fresh resolver's alternative 0.5.0 / 0.6.0 pair.

The measurements below are retained from the AMD validation archive.
During repository assembly, the four vendor-neutral patches were compared
byte-for-byte with CUT. The hsaco images are unchanged. All nine exception-site
lists were empty: their TOML counts are retained, and registration reconstructs
typed empty vectors instead of shipping binary Julia serialization files.
Capture now rejects nonempty sites until explicitly supported in this text-only
metadata profile. No Julia build or GPU test was rerun during assembly.

AMDGPU 2.13.1 names its compilation/cache entry point **`hipfunction`**, used by
`@roc` and `KernelInterface.kernel_function(::ROCBackend, ...)`. There is no
`rocfunction` entry point in this release. The sealed cache is installed at that
existing entry point; applications keep using ROCArray, `@roc`, KA and broadcast.

## Baseline

These are measured verifier counts with pristine releases plus **CUT-01/02/03/06**,
applied unchanged, and GPUCompiler preference `runtime_codegen=false`. There were
no AMD-specific runtime patches or JLL init stubs in this baseline.

| Program | Errors | Warnings |
|---|---:|---:|
| ROCArray + `@roc` vadd | 226 | 0 |
| KA saxpy on ROCBackend | 226 | 0 |
| `y .= 2f0 .* x .+ y` | 226 | 0 |
| All three + GC and synchronization | 230 | 0 |
| Unregistered-kernel lookup and invalid launch | 226 | 0 |

The baseline error probe attempts an ordinary JIT lookup of the unregistered
function, then a launch with groupsize zero. The final probe additionally requires
the sealed typed cache miss, checks the HIP invalid-launch code, and exercises
formatting the real HIP error. This strengthening exposed the need for a concrete
HIPError message field.

Diagnostics grouped by their causal path (counts are exclusive; shared error
rendering frames are attributed to initialization first):

| Root cause | Each individual program | Combined |
|---|---:|---:|
| AMDGPU initialization, discovery and reflective diagnostics | 167 | 167 |
| ROCm artifact selection at runtime | 5 | 5 |
| Unused JLL initialization / lazy library loading | 16 | 16 |
| Hostcall state and callbacks | 6 | 6 |
| Reflective pointer printing reached through hostcall cleanup | 8 | 8 |
| Background task / REPL error rendering | 8 | 8 |
| Runtime compiler cache lookup | 2 | 6 |
| Cooperative wait's world-age invocation | 2 | 2 |
| Stream query / task-state inference cycle | 3 | 3 |
| Untyped storage finalizer | 3 | 3 |
| Runtime memory-pool preference | 2 | 2 |
| Abstract pool status reference | 2 | 2 |
| Open-ended reclaim callback list | 2 | 2 |
| **Total** | **226** | **230** |

`../../amd/app/diagnostics.py` implements this grouping. Only verifier summaries are retained
in `../../amd/logs/`; raw logs remain task scratch. Ordinary precompile warnings, such as
Random123's CPU AES warning, are distinct from verifier warning counts.

## Implementation and burn-down

- Exact `(F, TT, canonical options)` methods enroll linked gfx1200 hsaco bytes.
  Canonical options are sorted and exclude `name`, which only labels generated
  code. A miss throws `Compiler.AOTCacheMiss` before asking for a device; there is
  no JIT fallback. Both `@roc` and KA enter through the same `hipfunction` gate.
- Capture uses a synthetic gfx1200 descriptor and external LLVM, with both GPU
  visibility variables set to `-1`. It obtains no device/context/allocation and
  rejects hostcalls and host relocations. Nine images cover vadd and all four
  KA launch modes for saxpy and broadcast. All nine have zero exception sites;
  exception metadata is nevertheless retained in the image registration.
- Registration checks the AMD HSA ELF64 shared-object header, gfx1200 ELF flags
  (`0x48`), the mangled callable/argument signature and the exported entry string.
  Runtime loading checks the actual device architecture and caches HIP handles
  per context in `OncePerProcess` state.
- A compile-time HIP path/soname preference replaces the mutable runtime provider
  binding only when code generation is disabled. Ordinary JIT provider selection
  stays intact. Memory-limit lazy state uses `OncePerProcess`; the pool status
  dictionary stores concrete reference values.
- ROCArray storage carries the concrete pool-free/no-op callback types only in
  sealed mode; JIT retains `DataRef{Managed{B},Any}`. Existing reference counting,
  stream-ordered frees and concrete stream/module finalizers provide the typed
  lifecycle. Specialized callable/context helpers retain these types.
- The pooled-stream query avoids re-entering task-state creation through
  `prepare_state`, like the existing synchronization worker does. This breaks
  the inference cycle without `@nospecialize` or an inference barrier.
- Static wait adapters, finite reclaim hooks and static background reporting
  close the remaining runtime graph. Hostcalls are rejected in this profile.
  Unused JLL/compiler initializers are app-side stubs.

| Step | Verifier errors / warnings | Runtime observation |
|---|---|---|
| Neutral patches only | 226/0 each; combined 230/0 | Normal JIT reference passes |
| Initial AMD sealed runtime | vadd 3/0 | Remaining errors are stream-query cycle |
| Query cycle removed | combined 0/0; initial error probe 0/0 | Numerical results pass; queue finalizer bug found |
| Queue atomic ordering corrected | combined 0/0 | Native shutdown signal warnings remain |
| Retirement queues removed | combined 0/0 | Existing typed lifecycle suffices |
| Explicit artifact HIP provider | combined 0/0 | Numerical checks pass, stderr empty |
| Compiler init stubs completed | combined 0/0 | Empty-depot execution passes quietly |
| GC and temporary-stream probe | 0/0 | Frees an abandoned array; temporary-stream vadd passes |

The first queue implementation used an invalid single compare-exchange ordering;
the GPU run caught finalizer errors even though its numerical main returned zero.
That implementation was fixed, then removed altogether by minimization. It is not
part of the delivered patches. `../../amd/app/run.py` rejects stderr diagnostics as well as
nonzero exit status, preventing such false positives.

## Minimization

The vendor-neutral patches are the supplied CUT patches byte-for-byte. The AMD
patch was reduced by removing the additional retirement-queue layer, both pointer
formatting changes, an unused HIP device callback specialization, an unused
priority callback specialization and a redundant pool-reference assertion.
Those removals were tested separately; see the `min-*` verifier summaries.

Two negative ablations are particularly useful:

- Removing AMD-05 still verifies **0/0**, but the resulting empty-depot binary
  fails to resolve `hipDeviceGet`: the runtime-initialized mutable library binding
  does not provide a usable sealed binding. The five-line provider policy stays.
- Restoring HIPError's abstract message field gives **2/0** in the strengthened
  error probe. The sealed concrete field stays, while JIT keeps AbstractString.
- Removing CUT-06 gives **4/0** in the combined program. ROCBackend needs the
  same finite launch dispatch as CUDA.
- Removing CUT-03 still builds **0/0** but fails on the GPU with a MethodError
  for the absent `static=Val(true)` wait adapter. It is required for execution.
- Removing CUT-02 fails before verification because the typed storage ABI needs
  `DataRef{D,F}`. Removing CUT-01 fails because the compile-time policy API is
  absent. Such load failures are recorded with unavailable verifier counts.
- Removing AMD-04 while retaining AMD-05 fails before verification because the
  sealed signature/registration API is absent. Every full patch was tested by
  removal independently, in addition to the smaller hunk/lifecycle removals.

Counts are patch insertions/deletions, including new files, rather than total
package source sizes. They describe the tested profile, not a proof of a unique
globally smallest patch.

| Package | Before minimization + / - | After minimization + / - |
|---|---:|---:|
| GPUCompiler | 14 / 5 | 14 / 5 |
| GPUArrays | 12 / 9 | 12 / 9 |
| GPUToolbox | 33 / 17 | 33 / 17 |
| AMDGPU (AMD-04 + AMD-05) | 288 / 44 | 196 / 35 |
| KernelAbstractions | 17 / 0 | 17 / 0 |
| **Total** | **364 / 75 (439)** | **272 / 66 (338)** |

The AMD-specific change is about 30% smaller; the full set is about 23% smaller.
`../../patches/amdgpu/STATS.json` records both per-patch and per-package counts.

Retained patch list:

1. **AMD-01 / CUT-01, GPUCompiler:** compile-time no-codegen policy, including
   skipping runtime compiler and REPL initialization.
2. **AMD-02 / CUT-02, GPUArrays:** optional concrete storage finalizer type,
   preserving the default Any layout.
3. **AMD-03 / CUT-03, GPUToolbox:** shared constructor/memo specialization and
   typed static wait adapter.
4. **AMD-04, AMDGPU:** the exact hsaco registry, typed storage/error/state paths,
   finite reclaim hooks, static diagnostics, process-local lazy state and the
   stream-query cycle fix. No extra resource queue is retained.
5. **AMD-05, AMDGPU:** five-line compile-time HIP provider binding. Its runtime
   necessity is demonstrated by the otherwise 0/0 failing ablation.
6. **AMD-06 / CUT-06, KernelAbstractions:** finite launch dispatch and typed tuning
   hook, independently confirmed necessary for ROCBackend.

These four neutral patches are byte-for-byte identical to the CUDA input. The
AMDGPU cache and provider policy mirror CUT-04/05's mechanisms without importing
CUDA's driver, module, memory or retirement architecture. No new `@nospecialize`
or inference barrier is introduced on a runtime path.

## GPU and deployment observations

Final builds use the fresh source tree reconstructed from the delivered patches.
Each native run below uses `JULIA_DEPOT_PATH=""`, exits zero, and emits zero bytes
on stderr. All arithmetic is checked against exact CPU results also checked by
normal Julia.

| Final program | Trim errors / warnings | GPU + empty depot |
|---|---:|---|
| vadd-sealed | 0 / 0 | PASS |
| ka-sealed | 0 / 0 | PASS |
| broadcast-sealed | 0 / 0 | PASS |
| all-sealed | 0 / 0 | PASS |
| errors-sealed | 0 / 0 | PASS |
| lifecycle-sealed (additional GC/stream probe) | 0 / 0 | PASS |

The lifecycle probe was built from the same minimized sources before the fresh
reproduction; the five required binaries were rebuilt from the fresh tree.
The negative control fails with **4 errors / 0 warnings**, confirming active
verification. No host executable or bundle is included in the deliverables.

`../../amd/app/test-cache.jl` passes changed-type/changed-option cache misses, canonical
option ordering, malformed/wrong-entry/wrong-architecture image rejection, and
assertions that registration and misses do not create a GPU context or initialize
the process-local module cache. The final ordinary-Julia regression passes all
numerical/error probes and explicitly verifies the default JIT storage layout is
`DataRef{Managed{HIPBuffer},Any}`. These checks use the reconstructed sources too.

Ordinary Julia with artifact ROCm passes vadd, KA, broadcast and the error probe;
the GPU reports gfx1200. Artifact ROCm_Runtime 10.2.1 provides HIP **7.17.26434**.
The sealed combined binary and lifecycle probe pass quietly, including with
`JULIA_DEPOT_PATH=""` for the native executable. No empty/task-local depot is
created or populated. Native artifact HIP libraries remain explicitly bound to
their installed absolute path: this is not a bundle or a relocation claim.

System HIP **7.1.52801** also computes the correct results. Ordinary Julia emits a
native SharedSignalPool shutdown warning (three signals in the combined probe);
the reduced sealed combined binary emits the same class of warning (two signals).
The final system-provider combined binary was rebuilt from the reconstructed
sources at **0/0** and run with an empty depot: its main exits zero and its stderr
contains the two-signal warning (71 bytes). Accordingly the strict runner labels
that provider run FAIL for cleanliness, while its numerical checks pass.
Artifact HIP is the quiet, preferred provider for this delivered profile. The
warning is not counted as a verifier warning and is not silently treated as a
clean runtime pass by `run.py`.

The profile supports enrolled, relocation-free, hostcall-free gfx1200 kernels and
device-backed ROCArray allocation. New signatures/options require enrollment and
rebuilding. Owner-carrying wrapped host buffers, arbitrary vendor-library handles,
collectives and other GPU architectures require additional typed enrollment and
validation; no runtime compiler is used as a fallback. Default JIT behavior is
preserved behind the preference. FACTORING.md explains the shared components and
why AMD's minimal lifecycle differs from CUDA's.
