# DiffEqGPU LV sweep rebuilt on CUT-01..06

Completed on both NVIDIA RTX A5000 GPUs (sm_86, 24564 MiB each). A fresh
pristine-release root plus CUT-01..06 and DEQ-01..09 builds `lv-sweep` with the
stock JuliaC CLI under `--experimental --trim=safe`: **0 errors / 0 warnings**
on the first build. Both adaptive runs are byte-identical to the phase-1 CSVs;
both fixed runs have maximum absolute endpoint error **0.0002729 ≤ 3e-4**.

No CUT or DEQ package patch needed changing or rebasing. The only application
adaptation is `patches/LV-CUT-01-registration.patch` (+11/-14 lines, including
the signature-check fixture). The executable is **18,634,984 bytes**.

## Inputs and source provenance

`inputs/READY` was present before extraction. Both `.sha256` checks passed, and
the hashes also match the operator's explicitly supplied values:

| Archive | SHA-256 |
|---|---|
| cut-out.tgz | b55260f2c08003ea26c13ddbd98c7725d83e8a63429b1e1b34614dbd1de5d5d1 |
| deq2-out.tgz | d9820d5c95b67abaca05225f9867e6dd435031a77af1236bec85b2feb835af76 |

The archives were extracted into `$TMPDIR/cut` and `$TMPDIR/deq2`; `inputs/`
was not used for extraction or build products. Fresh CUT sources were generated
with the supplied `setup.jl` logic into `$TMPDIR/root`. The delivered setup
copy accepts the extracted CUT directory and omits its scratch git commits and
identity overrides to respect factory rules. Its pins and patch contents are
unchanged. DiffEqGPU 3.21.6 came from its pristine registry archive, tree
`ae05e418391b63fb2aa6f6a27918ee0c8daee667`, not the older FINAL vendor tree.

Reversing the supplied patches in temporary copies reproduced the exact
pristine registry Git tree hashes for GPUCompiler, GPUArrays, GPUToolbox,
CUDACore, CUDA_Driver_jll, KernelAbstractions, and DiffEqGPU. All 209 phase-2
manifest dependency records were preserved apart from source-path relocation.
The sealed and capture dependency records are identical; their runtime-codegen
preferences differ as intended. The relocation-sensitive project hash was
updated without resolving or changing versions.

## Patch application

Every patch below passed `git apply --check` and then applied cleanly, in its
set's numeric order. No offsets, fuzz, or rebased replacement was needed.

| Patch | Package/version | Result |
|---|---|---|
| CUT-01-GPUCompiler-codegen-policy | GPUCompiler 2.25.0 | Clean |
| CUT-02-GPUArrays-typed-finalizer | GPUArrays 12.3.0 | Clean |
| CUT-03-GPUToolbox-memo-static-wait | GPUToolbox 3.7.0 | Clean |
| CUT-04-CUDACore-sealed-runtime | CUDACore 6.5.1 | Clean |
| CUT-05-CUDA_Driver_jll-system-policy | CUDA_Driver_jll 13.5.0+1 | Clean |
| CUT-06-KernelAbstractions-finite-launch | KernelAbstractions 0.10.9 | Clean |
| DEQ-01-ka-compat | DiffEqGPU 3.21.6 | Clean |
| DEQ-02-cudacore-extension | DiffEqGPU 3.21.6 | Clean |
| DEQ-03-specialize-solve-keywords | DiffEqGPU 3.21.6 | Clean |
| DEQ-04-propagate-ensemble-settings | DiffEqGPU 3.21.6 | Clean |
| DEQ-05-specialize-rng-forwarding | DiffEqGPU 3.21.6 | Clean |
| DEQ-06-unbox-tstops | DiffEqGPU 3.21.6 | Clean |
| DEQ-07-static-isbits-problem-fields | DiffEqGPU 3.21.6 | Clean |
| DEQ-08-cudacore-bitstype-validation | CUDACore 6.5.1 after CUT-04 | Clean; unchanged |
| DEQ-09-finite-save-mode-launch | DiffEqGPU 3.21.6 | Clean |

The earlier FINAL-01..06 patches were not applied. Per-patch summaries are in
`logs/cut-application.txt` and `logs/deq-application.txt`; pristine source checks
are in `logs/pristine-sources.txt`.

## Minimal registration adaptation and recapture

`LV-CUT-01-registration.patch` changes only the LV registration and its check:

- Use `CUDACore.aot_signature(kernel, args; ndrange)` to derive the exact tuple
  and canonical options `(always_inline=false, fastmath=false)`, dropping `name`.
- Use `AOTImage(typeof(kernel.f), tt, cubin)` so CUT validates the cubin entry
  against the mangled signature and reads its SM. Assert the entry matches the
  regenerated `.entry` file and its architecture is 8.6. A differing option
  value throws the typed `AOTCacheMiss`.
- Enroll the same three concrete LV array types with `aot_array_kinds` and
  `aot_extra_kinds`, replacing FINAL's retired/held queue API.

The phase-2 capture tooling itself is unchanged. It freshly regenerated all
three PTX/cubin/entry sets with `CUDA_VISIBLE_DEVICES=-1`, explicit sm_86 target,
and the pinned ptxas. It asserted CUDA stayed uninitialized throughout. The
phase-1, recaptured, and enrolled argument tuple types are identical for all
three kernels; canonical options and entry/SM checks pass without a GPU context.
Capture and signature-check processes emitted no warnings.

| Kernel | Cubin bytes | SM |
|---|---:|---:|
| adaptive GPUTsit5 (`ode_asolve_kernel`) | 102,912 | 86 |
| fixed GPUTsit5 (`ode_solve_kernel`) | 47,912 | 86 |
| `fill_time_kernel!` | 12,200 | 86 |

The regenerated files are in `../../diffeqgpu/app/capture/`; `logs/cubins.json` records sizes
and SHA-256 hashes. No pre-supplied cubin was used for the validated executable.

## Safe build

| Build | Attempts | Exit | Trim errors | Trim warnings | Total seconds |
|---|---:|---:|---:|---:|---:|
| lv-sweep, stock JuliaC 0.3.12 | 1 | 0 | 0 | 0 | 299 |

The command uses `julia +1.13` (1.13.3) from PATH, the shared default depot,
`JULIA_NUM_PRECOMPILE_TASKS=1`, one build at a time, and `timeout 40m`.
Experimental safe trimming and the stock verifier were used throughout: no
custom verifier, unsafe trim mode, diagnostic suppression, or bundle.
The build precompiled 229 dependencies in 287 seconds, then compiled and linked
successfully. There were no build warnings. Successful safe verification is
silent, so the successful compiler exit and absence of nonzero verifier counts
are recorded as 0/0 in `logs/build.txt`. No burn-down rebuild was needed.

`../../diffeqgpu/app/sweep.jl` retains
`ODEProblem{false, SciMLBase.FullSpecialize}`; signature verification asserts
FullSpecialize. The existing DEQ callable specialization remains intact. No
`::Function` callable erasure, `@nospecialize`, or `inferencebarrier` workaround
was added. CUT's already-reviewed finite-dispatcher/diagnostic annotations
remain unchanged.

Binary: `bin/lv-sweep`, **18,634,984 bytes** (17.77 MiB).
SHA-256: `d7645add49ed0b8d3b12df28d0e725b1a9ba667dfb8d76c419e7a3e010189b8a`.
This run uses stock JuliaC CLI defaults; phase 2 used a custom object driver
with explicit IR/metadata stripping, so their binary sizes use different build
settings. The executable depends on this host's shared Julia runtime and
artifact paths.

## Both-GPU validation

The same executable ran sequentially with `CUDA_VISIBLE_DEVICES=0`, adaptive
then fixed, followed by `CUDA_VISIBLE_DEVICES=1`, adaptive then fixed. Each run
used visible device 0 and a 600-second cap.

| GPU | Mode | Trajectories | Exit | Maximum absolute endpoint error | Result |
|---|---|---:|---:|---:|---|
| 0 — RTX A5000 sm_86 | adaptive | 4096 | 0 | 0 | CSV byte-identical |
| 0 — RTX A5000 sm_86 | fixed | 4096 | 0 | 0.0002729 | ≤ 3e-4 |
| 1 — RTX A5000 sm_86 | adaptive | 4096 | 0 | 0 | CSV byte-identical |
| 1 — RTX A5000 sm_86 | fixed | 4096 | 0 | 0.0002729 | ≤ 3e-4 |

All trajectory IDs, parameter fields, row counts, and finite endpoint values
passed comparison against each GPU's supplied phase-1 reference. The comparison
enforces byte identity for adaptive mode and the strict absolute `3e-4` maximum
for fixed mode, in addition to the phase-2 atol/rtol checks. No GPU run emitted
application warnings or errors. Full CSV results and references are retained in
`results/` and `reference/`; summary data is in `logs/comparison.json`,
`logs/lv-cut-gpu-results.json`, and `lv-cut-comparison.csv`.

## Retained files

The repository contains the validated CUT-based app, recaptured kernel images,
reference CSVs, four result CSVs and small summary logs under `diffeqgpu/`.
Package patches and the already-applied registration adaptation are under
`patches/diffeqgpu/`. See REPRODUCE.md for commands using this repository layout.
The native executable and the original host environment dump are excluded.
The numerical and verifier results above are supplied validation provenance;
repository assembly did not run Julia builds or GPU tests.
