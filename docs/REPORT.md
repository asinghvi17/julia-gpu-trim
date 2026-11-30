# CUT-DOWN report

## 1. Outcome

The FINAL-01..06 patch set was cut down to CUT-01..06 (`patches/cuda/`). All six
programs (`p2-aot`, `p2-ka`, `p2-broadcast`, `p2-all`, `p2-errors`, and the new
`p2-release-failure` probe) build with the stock JuliaC 0.3.12 CLI under
`--experimental --trim=safe` with 0 errors and 0 warnings, and a fresh root created from the
pristine releases plus the CUT patches (`tools/setup.jl`) builds `p2-all` at 0/0 as
well. Default JIT mode keeps the pristine `DataRef{D,Any}` layout (F1 fixed). Cleanup
semantics and real error details are intact: the release-failure path is now exercised by
a trimmed probe, the launch diagnosis works in sealed mode, and the cache miss is a typed
exception.

Lines changed per package, counted from the patch files (`STATS.json`, `+`/`-` lines):

| package | before (FINAL) | after (CUT) |
|---|---|---|
| GPUCompiler | 14 / 5 | 14 / 5 |
| GPUArrays | 9 / 5 | 12 / 9 |
| GPUToolbox | 33 / 17 | 33 / 17 |
| CUDACore | 689 / 157 | 491 / 136 |
| CUDA_Driver_jll | 37 / 0 | 38 / 0 |
| KernelAbstractions | 17 / 0 | 17 / 0 |
| total | 799 / 184 (983) | 605 / 167 (772) |

CUDACore's patch is 27 % smaller (and 32 % smaller before S12/F2 added the totality and
`AOTCacheMiss` lines back). GPUArrays grew by three lines to keep the default layout
explicit; CUDA_Driver_jll by one for F10.

## 2. Simplifications

Landed: S2 (F1), S1 with S4, S3 (non-closure fallback form), S6, S10, S7, S9, S12 with F2,
F10. Partial: S5 (the pristine `defer_release` keyword body and `destroy_later` via
`discard` cannot be resolved inside the sealed release cycle; `scoped_kernel_launch`
stays duplicated to keep the JIT's `@nospecialize` semantics). Skipped: S8, S11 (need a GPU
box and bundle builds; medium/high risk). The per-step record with every build attempt,
error counts and root causes is `CUTDOWN.md`; `build-results.txt` has the raw
verifier summaries.

The one review item I could not confirm as stated: F6 locates the cubin's SM in the low
byte of `e_flags`; these cubins carry it in bits 8–15 (low byte 0x04, byte 1 0x56 = 86),
which is what `AOTImage` reads.

## 3. What a sealed Julia 1.13 image needs (rules learned, kept in the code as comments)

- Asynchronous cleanup is one inference cycle. Inside it, a call to an in-progress frame
  has no edge, so the inliner needs a *compileable* signature: an `Any` argument resolves
  only through a `@nospecialize`d parameter; an abstract non-`Any` call-site type never
  does. Hence the finite `dispatch_enrolled(f, @nospecialize(x), kinds)` with the
  `if x isa T; f(x::T); else recurse; end; return` shape, and `HeldResource.action::Any`.
- Closures over a release action nest its type one level deeper than inference follows,
  so `context!(f, x, ctx)` passes the action positionally.
- Keyword bodies (`#f#N`) reached from within the cycle have no CodeInstance; the two
  release sites that construct actions while releasing use positional forms.
- A call that must throw is still reported (as a warning) when it is dynamic; the exception
  caught by `catch` is `Any`, so `diagnose_launch_failure(f, @nospecialize(err); …)`.
- Default struct printing (`show_default`) and `string` with more than ten arguments are
  reflective/dynamic; `CuDim3` has an explicit `show`, and the long P2P message stays
  split in two.
- `redirect_stderr`'s do-block form restores an abstractly typed stream; redirect between
  concrete `IOStream`s instead (probe only).

## 4. Deliverables

- `patches/cuda/CUT-01..06-*.patch` with one-line rationales, applying in order to the pristine
  releases (verified by `git apply` into pristine archives and `diff -r` against the working
  trees); `patches/cuda/STATS.json` (before/after).
- `app/`: programs, registrations, capture/assemble scripts, `build.sh`, `run-gpu.sh`,
  `env.sh`, `build-bundle.sh`, new `p2-release-failure(.jl|-local.jl)`,
  `negative-control.jl`; `SHA256SUMS` regenerated (vadd re-captured for sm_86/PTX 7.1).
- `environment/`: sealed Project/Manifest/LocalPreferences (path deps into `../src`).
- `tools/`: `setup.jl` (sources + patches + environments into a root), `export-patches.py`,
  `lifecycle.jl`, `test-memo.jl`, `test-diagnostics.jl`, `test-periodic-gpu.jl`.
- `CUTDOWN.md`, `REPRODUCE.md`, this report.

## 5. Verification done here (CPU only)

- Trimmed builds: all six programs 0/0 (`final-*`), `p2-all` from the from-patches root 0/0,
  negative control 2 errors.
- Trimmed `p2-release-failure` binary: exit 0, one report with the original message.
- Trimmed `p2-errors`: passes the cache-miss check, then fails at the first GPU use with
  the real "CUDA driver not found" message (expected here).
- `tools/lifecycle.jl` in sealed and JIT mode, `app/test-cache.jl`, `app/test-ka-cache.jl`,
  `tools/test-memo.jl`; the F1 probe (`CuArray.data::DataRef{Managed{DeviceMemory},Any}` in
  JIT mode); `CuDim3` prints identically to the default.
- Registration check: the three cubins' entries equal `mangle_sig` of the registered
  signatures and report SM 8.6; wrong cubins and PTX are rejected.

## 6. Needs GPU confirmation (see REPRODUCE.md §3)

1. Both-GPU runs of all six binaries; `p2-all` covers the new dispatcher, the context
   restoring release path and the `destroy_later`/`discard` forms.
2. The re-captured `vadd.cubin` (entry/SM verified, not launched).
3. `p2-errors`' new expectations (`AOTCacheMiss`, diagnosed `ErrorException`).
4. F2 behaviour of `host_pool`/`unified_pool` and the version functions on a real driver.
5. `tools/test-diagnostics.jl`, `tools/test-periodic-gpu.jl`, and the bundle variants.

## 7. Historical provenance

These are the original CPU validation results on Julia 1.13.2. The task supplying this archive reports subsequent validation on two RTX A5000s (12/12 runs). No GPU validation is performed by the POCL lane.
