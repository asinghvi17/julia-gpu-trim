# CUT-DOWN log

Starting point: the integration worker's FINAL-01..06 patches (`inputs/i-out.tgz`) against
GPUCompiler 2.25.0, GPUArrays 12.3.0, GPUToolbox 3.7.0, CUDACore 6.5.1, CUDA_Driver_jll
13.5.0+1 and KernelAbstractions 0.10.9. Every step below was verified by a `juliac
--experimental --trim=safe` build of `p2-all` (plus the programs it could affect) with the
stock JuliaC 0.3.12 CLI on Julia 1.13.2, CPU only. "0/0" means the verifier reported no
error and no warning (it prints the summary line only when either is nonzero; a negative
control, `app/negative-control.jl`, produces 2 errors, so the count is real).

Line counts are `git diff --shortstat pristine` of the CUDACore working tree after the
step (insertions/deletions), unless stated otherwise. FINAL baseline: CUDACore 676/144,
GPUArrays 9/5, GPUCompiler 14/5, GPUToolbox 33/17, CUDA_Driver_jll 37/0, KA 17/0.

| step | result | CUDACore diff after | builds |
|---|---|---|---|
| baseline (FINAL) | 0/0 | 676/144 | `baseline` 0/0 (167 s, cold) |
| S2 (fix F1) | landed | 681/147 (GPUArrays 12/9) | `s2` 0/0 |
| S1 (+S4) finite dispatcher | landed | 460/116 | `s1` 17 err, `s1b` 2 err (rejected), `s1c` 0/0 |
| S3 drop ContextScope | landed (fallback form) | 431/109 | `s3` 52 err, `s3b` 4 err, `s3c` 0/0 |
| S5 revert churn | partial | 407/104 (with S6) | `s5s6` 7 err, `s5s6b` 7 err, `s5s6c` 5 err, `s5s6d` 0/0 |
| S6 delete speculative APIs | landed | (above) | (above) |
| S10 one reporter per mode | landed | 411/105 | `s10` 6 err (probe), `s10b` 0/0 ×2 |
| S7 canonical options, cubin checks | landed | 449/105 | `s7` 0/0 ×2 |
| S9 keep launch diagnosis | landed | 447/106 | `s9` 0/0*, `s9b` 4 err + 4 warn, `s9c` 0/0*, `s9d` 8 err, `s9e` 0/0 ×2 |
| S12 cosmetic + F2 | landed | 491/136 | `s12` 4 err, `s12b` 0/0 ×2 |
| F10 string "false" | landed | CUDA_Driver_jll 38/0 | (no build impact) |
| S8, S11 | skipped | | |
| final, all six programs | 0/0 | 491/136 | `final-*` 0/0 ×6, `repro-p2-all-local` 0/0 |

`*` 0/0 but a `code_typed` probe showed the diagnosis call still dynamic (see S9).

## S2 — keep `DataRef{D,Any}` as the default (fixes F1)

GPUArrays: `DataRef{D,F}` gains the finalizer type parameter, but `DataRef(f, ref)` keeps
returning `DataRef{D,Any}`, so default JIT code sees the pristine layout. Checked with
`cut/dataref-check.jl`: in JIT mode `CuArray.data` is `DataRef{Managed{DeviceMemory},Any}`
and `DataRef(closure, 1)::DataRef{Int,Any}`. CUDACore's `storage_ref(f, managed)` builds the
typed `DataRef{Managed{M},F}` only in sealed mode, and `CuArray.data` is the four-way union
of the finalizers CUDACore constructs. The early `aot_check_array_type` in the `undef`
constructor was dropped (enrollment is checked when the finalizer is registered). GPUArrays
patch: 9/5 → 12/9 (three more lines, for the explicit default). Build `s2`: 0/0.

## S1 (+S4) — one finite dispatcher replaces the per-kind queues

`src/resources/sealed.jl` shrank from ~178 lines of per-kind typed queues to ~50 lines:
`dispatch_enrolled(f, x, kinds)` walks the `aot_kinds()` tuple with `x isa T ? f(x::T) :
recurse`, `is_enrolled`/`aot_check_enrolled` reuse it, and `aot_kinds()` is one tuple of
resource and action types plus `aot_extra_kinds()`. Pristine `Retired`/`RetiredList`,
`retired_backlog` and `Vector{HeldResource}` are back in both modes; the sealed branches
of `retire!`, `hold!`, `release_held!`, `drain_retired` are gone; `call_sealed_release` is
gone and `run_release` calls `action.f(action.obj)` in both modes (S4), with a single
`(::SynchronizedRelease{typeof(identity)})(@nospecialize(x))` method.

Attempts: `s1` (17 errors: unresolved call/invoke in the dispatcher, `release_retired`,
`run_release`). Root causes, found with `code_typed` probes and the minimal reproductions in
`cut/mini*.jl`: inside an inference cycle, calls to in-progress frames have no edge, and
the inliner then needs a compileable signature; an `Any` argument is compileable only if the
parameter is `@nospecialize`d, and an abstract non-`Any` call-site type (`ReleaseAction`)
never is. Fix: `@nospecialize(x)` on the dispatcher and the single `release_resolved(f, x)`
entry, `HeldResource.action::Any`, the `if/typeassert/return` body shape. `s1b` tried
enrolling the generic `CuArray{<:Any,<:Any,M}` instead of the exact array type: 2 errors
(downstream `unsafe_free!` methods are declared on wider abstract types, so the invoke in
the cycle is not compileable); rejected, the app enrolls its exact array type via
`aot_array_kinds`. `s1c`: 0/0. Removed 221/28 lines. `@generated` unrolled dispatchers
(`cut/mini3.jl`) stayed dynamic and were not used.

## S3 — drop `ContextScope`

`s3` used `context!(ctx) do ... end` closures in `run_release`/`free_cached_block!`: 52
errors (the closure nests the action type one level deeper than inference follows through
the recursive cleanup graph). Fallback from the review: a non-closure
`context!(f, x, ctx)` form, with `context!(f, ctx) = context!(call_nullary, f, ctx)`.
`s3b` with an untyped `x` gave 4 errors (`context!(call_nullary, f::Any, ctx)`); `x::X
where {X}` fixed it (Julia does not specialize an untyped parameter that only forwards a
callable). `s3c`: 0/0. Removed 29/7 lines; one context protocol remains.

## S5 — revert churn (partial)

Restored pristine shapes: `Retired`/`RetiredList`/`push_retired!`/`retire!`,
`resource_finalizer`, `defer_release` with keyword arguments and its pristine body, the
pristine `RetiredOwner`/`release_failed!` call forms. Not restorable:

* `destroy_later(f, obj) = defer_release(f, obj; blocking=true)` and
  `defer_release(free, mem; ctx, blocking=true)` at `backends.jl:162,186`: the keyword body
  `#defer_release#N` reached from within a release cycle has no CodeInstance (`s5s6`,
  `s5s6b` with `@inline`: 7 errors). Positional `discard(ReleaseAction(free, mem, mem.ctx,
  true))` fixed the backends sites, but `destroy_later` itself remained unresolved
  (`s5s6c`, 5 errors): `discard` of a blocking action is a type-level cycle
  `free_now → destroy_later → release_now → free_now`. FINAL's cycle-free `destroy_later`
  (hold or retire directly, which is what `discard` does for a blocking action anyway) is
  kept, with a comment. `s5s6d`: 0/0.
* The duplicated `scoped_kernel_launch`: a shared inner function would lose the JIT's
  `@nospecializeinfer`/`@nospecialize` semantics (it is compiled once per capture, not per
  kernel), so the two methods stay.

## S6 — delete speculative APIs

Removed `aot_handle_cache_kinds`/queues, `aot_extra_reclaimable_kinds`, the
`register_reclaimable!` enrollment check, and the HandleCache enrollment plumbing; sealed
`foreach_reclaimable` dispatches over the three reclaimables CUDACore itself registers.
`tools/lifecycle.jl` trimmed accordingly (it enrolls its mocks through `aot_extra_kinds`).
S5+S6 together: 431/109 → 407/104.

## S10 — one failure reporter per mode (F7)

Sealed `release_failed!` reports through `report_background_error` only; the JIT keeps
`@error`. New trimmed probe `app/p2-release-failure.jl`: retires a resource whose
`release_now` throws, drains, and checks (in-process, by capturing fd 2) that the report
appears exactly once with the original message and that the resource is held. It needs no
GPU: it builds at 0/0 and exits 0 on this host (`final-p2-release-failure-local`). First
build (`s10`, 6 errors) was the probe's own fault: `println` to the abstract `stdout` and
the do-block `redirect_stderr`, which restores an abstractly typed stream; the probe now
redirects between concrete `IOStream`s. `tools/lifecycle.jl` asserts the log record only
in JIT mode. 407/104 → 411/105.

## S7 — canonical AOT options and cubin integrity (F5, F6)

`aot_cufunction` looks up `aot_options(options)`: keys sorted, `name` dropped (it only
labels generated code). `AOTImage(F, TT, cubin)` derives the entry from
`GPUCompiler.mangle_sig(Tuple{F, TT.parameters...})`, requires it as a NUL-terminated
symbol in the cubin, and reads the SM from the ELF header (`e_flags` bits 8–15, which is
where these cubins carry it; the review said the low byte). `CUDACore.aot_signature(obj,
args; ndrange)` computes a `@kernel` launch's `(f, tt, options)`. The app's
`ka-signature.jl`/`broadcast-signature.jl` shrank to the null-array helper and the
broadcast expression; the registrations no longer read TOML and no longer pass an entry
or `v"8.6"`. `cut/s7-check.jl` confirmed all three entries equal the previously captured
ones and all three cubins report SM 8.6; misses and wrong cubins are rejected. `vadd` was
re-captured for sm_86/PTX 7.1 (it was sm_75/6.5 while the cubin was assembled for sm_86)
and re-assembled here with ptxas; the new cubin differs only in metadata. Builds `s7`
(p2-all, p2-errors): 0/0. +38 lines in CUDACore, −24 in the app.

## S9 — keep `diagnose_launch_failure` in sealed mode (F3)

Dropping FINAL's two sealed `rethrow()` lines built 0/0 (`s9`), but a `code_typed` walk
(`cut/probe-launch.jl`) showed the `kwcall` to the diagnosis still dynamic: the exception
from `catch` is `Any`, the method's `err` parameter is specialized, and the verifier only
downgrades it to a warning because the call must throw (`s9b` showed 4 such warnings next
to 4 app errors). Per the brief, warnings are not trim-safe, so `err` is now
`@nospecialize`d, which makes the call an `invoke` (`cut/probe-diag.jl`). The body then
compiled and exposed `show(::CuDim3)` going through the reflective default printer (`s9d`,
8 errors); an explicit `Base.show` for `CuDim3` reproduces the default text exactly
(checked in JIT mode). `p2-errors` now expects the diagnosed `ErrorException` ("Block
dimensions … are not positive") like the JIT. `s9e`: 0/0 for both. 449/105 → 447/106.

## S12 — cosmetic (F17–F19, F22) and F2

* F2: `init_runtime_version`/`init_compiler_version` are total: they cache the exception
  and `runtime_version()`/`compiler_version()` rethrow it on every call, so the original
  message survives instead of "initializer failed previously". `init_host_pool`/
  `init_unified_pool` run entirely inside `try_create_pool`, so a transient `CuError` while
  querying devices leaves memory unpooled instead of latching. `memory_limits`,
  `host_pool`, `unified_pool` are the `OncePerProcess` objects themselves (callable), no
  `foo() = _foo()` indirection; `begin … end::T` vestiges removed.
* F17: addresses print as `repr(UInt(ptr))` (hex).
* F19: the `""" * """` split in `take_ownership!` is needed (`s12`, 4 errors: `string`
  with more than ten arguments is not resolvable) and now has a comment.
* F22: `AOTCacheMiss(f, tt, options) <: Exception` replaces the bare `ErrorException`;
  its `showerror` keeps the old text. The app, `miss-gpu.jl`, `test-cache.jl`,
  `test-ka-cache.jl`, `tools/test-diagnostics.jl` check the type.
* The 4-byte magic vector became `view(image, 1:4) == b"\x7fELF"`.

`s12b` (p2-all, p2-errors): 0/0. 447/106 → 491/136; most of the growth is F2 (two
`try/catch` wrappers and the result checks) and `AOTCacheMiss`.

## F10

`CUDA_Driver_jll`: `SYSTEM_DRIVER_ONLY` accepts `compat = false` and `"false"`. 37/0 → 38/0.

## Skipped

S8 (stop bundling the toolkit) and S11 (replace `__init__` overrides) were not attempted:
both are medium/high risk and need a GPU box and bundle builds, which this host does not
have and the brief excluded. The four JLL stubs and the artifacts-directory override from
FINAL remain unchanged.

## CPU checks run at the final state

`tools/lifecycle.jl` (sealed and JIT), `app/test-cache.jl`, `app/test-ka-cache.jl`,
`tools/test-memo.jl` (sealed), `cut/dataref-check.jl` (JIT), the trimmed
`p2-release-failure` binary (exit 0), `p2-errors` binary up to the first GPU use (cache
miss path passes; then "CUDA driver not found", the real error). `tools/setup.jl` rebuilt a
fresh root from the pristine releases plus the CUT patches, and `p2-all` built 0/0 from it.
