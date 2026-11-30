# Local run before workflow creation

All five lane phases were executed on 2026-11-30 before writing `pocl.yml`.
Platform: Linux x86_64, Julia **1.13.3** through `julia +1.13`, shared default depot,
`JULIA_NUM_PRECOMPILE_TASKS=1`, no GPU computation and no bundles. CUDA visibility was
empty in every lane subprocess. POCL cache files stayed in task scratch because its
default user cache directory was not writable. Retained scratch was 46 MiB at the final
check, below 1 GiB; generated build directories were removed after every trim probe.

Input SHA-256 verified against both the sidecar and the supplied value:
`b55260f2c08003ea26c13ddbd98c7725d83e8a63429b1e1b34614dbd1de5d5d1`.
All ten supplied kernel payload/metadata checksums also passed.

| Lane step | Result | Seconds | Evidence |
| --- | --- | ---: | --- |
| Install pristine pins, verify source trees, apply CUT-01..06 | PASS | 9.85 | Fresh source copies; all patch applications and release hashes passed |
| Add OpenCL/POCL and compiler test dependencies | PASS | 3.03 | Patched package versions/paths retained |
| KA CPU + OpenCL CLArray kernels | PASS | 13.06 | 24 numerical assertions, plus CPU device/backend and JIT DataRef layout checks |
| JIT lifecycle | PASS | 2.49 | Archive lifecycle suite with `runtime_codegen=true` |
| Exact POCL trim input, run untrimmed JIT | PASS | 1.45 | Saxpy output correct |
| GPUCompiler upstream subset | PASS | 67.12 | 13 native testsets (65 assertions), 12 SPIR-V testsets × 2 backends (72 assertions) |
| Sealed lifecycle | PASS | 3.26 | Mock resources, holds, failure retention, reference counts and races |
| Sealed `test-cache` | PASS | 2.07 | ELF/entry/SM validation and typed misses |
| Sealed `test-ka-cache` | PASS | 2.48 | Exact KA signature/options and cache misses |
| Sealed `test-memo` | PASS | 2.97 | Upstream memo/concurrency/serialization cases |
| Sealed cleanup-failure program | PASS | 2.10 | Exactly one original failure report; resource retained |
| Sealed error program `--cache-only` | PASS | 2.94 | Original unsupported-option `AOTCacheMiss`; no CuArray allocation |
| Trim cleanup-failure | PASS, 0 errors / 0 warnings | 94.19 | JuliaC exit 0 |
| Run cleanup-failure executable | PASS | 0.25 | Exit 0 |
| Trim original error program, cache-only wrapper | PASS, 0 / 0 | 9.45 | JuliaC exit 0 |
| Run error executable `--cache-only` | PASS | 0.25 | Exit 0 |
| Trim KA-on-POCL | EXPECTED VERIFIER FAILURE, **445 / 4** | 10.16 | JuliaC exit 1; baseline comparison passed; no binary expected |

Timings are individual elapsed durations, not a cold CI wall-time estimate: independent
test phases overlapped during local validation and the shared depot was warm. Source
setup was repeated into fresh roots; the final setup includes release-tree integrity
checks. Trim counts were measured twice in separate setup roots and matched exactly.
All final commands used the same checked-in `run.py` that the workflow invokes.
[local-results.json](local-results.json) preserves the measured exit codes, timings and
counts without raw logs or machine paths.

Pinned stack: GPUCompiler 2.25.0, GPUArrays 12.3.0, GPUToolbox 3.7.0, CUDACore 6.5.1,
CUDA_Driver_jll 13.5.0+1, KA 0.10.9, LLVM 10.8.1, JuliaC 0.3.12. CPU additions:
OpenCL 1.0.0, pocl_jll 7.2.2+21, FileCheck 1.2.0, ScopedValues 1.6.2,
SPIRV_LLVM_Translator_jll 23.1.4+5, SPIRV_LLVM_Backend_jll 23.1.4+6 and
SPIRV_Tools_jll 2025.4.0+0. KA's standalone runtime resolved to
pocl_standalone_jll 7.2.3+9.

Initial harness failures were corrected before the final runs: missing direct
`ScopedValues` dependency; an upstream native test that also required PTX helpers (the
lane selects native/SPIR-V-only cases); and POCL's unwritable default cache directory.
An extracted cache-miss-only program initially had 4 verifier errors because removing
the rest of `p2-errors` changed its inference graph. The final wrapper preserves the
original program and adds `--cache-only`. A previously started runner still using the
old argument list attempted CUDA initialization and returned `CUDA_ERROR_NO_DEVICE`;
it performed no GPU computation. The corrected runner and trimmed executable both
passed with `--cache-only`. No CUT patch was changed to make these tests pass.

To repeat, choose a fresh `work-pocl` directory and run from the repository root:

```sh
export JULIA_NUM_PRECOMPILE_TASKS=1
python3 ci/pocl/run.py setup --root work-pocl
python3 ci/pocl/run.py jit --root work-pocl
python3 ci/pocl/run.py compiler --root work-pocl
python3 ci/pocl/run.py sealed --root work-pocl
python3 ci/pocl/run.py trim --root work-pocl
```

`baseline.json` is the tracked verifier metric, with separate error and warning ceilings
for each probe. To intentionally remeasure it after reviewing a change, run the trim
phase with `--record-baseline`, inspect the full diagnostics in `work-pocl/results/`,
and review the baseline diff. CI never uses that option. A timeout, crash or missing
verifier result cannot be treated as a passing 0/0 result. Every juliac invocation runs
serially under `timeout 40m`. Hosted CI uses two precompile tasks for setup/tests and
one for each trim build.
