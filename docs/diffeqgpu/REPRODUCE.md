# Reproduce the CUT-based Lotka–Volterra sweep

Run from the repository root with **Julia 1.13.3**, using `julia +1.13`
from PATH and the default shared depot. Use a fresh `$TMPDIR/lv-source`;
setup refuses to overwrite package source trees. Builds are serial.

## Sources and pinned environments

The setup script installs the pinned CUDA releases and applies CUT-01..06.
Download the pristine DiffEqGPU 3.21.6 registry tree, then apply DEQ-01..09.
DEQ-08 targets CUDACore after CUT-04. The preparation script relocates the
checked-in environment templates to the fresh source tree without changing
dependency records. It writes the relocated environments under `diffeqgpu/`.

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no diffeqgpu/tools/setup.jl "$TMPDIR/lv-source"
curl --silent --show-error --fail --location --retry 2 --max-time 120 -o "$TMPDIR/DiffEqGPU.tgz" https://pkg.julialang.org/package/071ae1c0-96b5-11e9-1965-c90190d839ea/ae05e418391b63fb2aa6f6a27918ee0c8daee667
mkdir -p "$TMPDIR/lv-source/src/DiffEqGPU"
tar -xzf "$TMPDIR/DiffEqGPU.tgz" -C "$TMPDIR/lv-source/src/DiffEqGPU"
python3 diffeqgpu/tools/prepare-deq.py "$TMPDIR/lv-source"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no --project=diffeqgpu/environment diffeqgpu/tools/instantiate.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no --project=diffeqgpu/capture-env diffeqgpu/tools/instantiate.jl
python3 diffeqgpu/tools/verify-sources.py "$TMPDIR/lv-source"
```

The source verifier reverses patches in scratch copies and checks seven pristine
registry Git tree hashes. Instantiation updates the relocation-sensitive project
hash without resolving dependency versions. The checked-in application already
includes LV-CUT-01-registration.patch; do not apply it twice.

## Offline capture and safe build

Capture uses sm_86 and the pinned ptxas without initializing CUDA.
Signature checks compare exact phase-1 argument types, canonical options and
the entry/SM metadata of each recaptured cubin.

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project=diffeqgpu/capture-env diffeqgpu/app/capture.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project=diffeqgpu/environment diffeqgpu/tools/check-signatures.jl
bash diffeqgpu/build.sh
```

The stock JuliaC 0.3.12 CLI uses `--experimental --trim=safe`, one precompile
task and `timeout 40m`. Expected build result: **0 errors / 0 warnings**.
The generated executable is `diffeqgpu/bin/lv-sweep`, excluded from this delivery.
Raw build diagnostics stay in task scratch; summaries go to `diffeqgpu/logs/`.

## Both-GPU validation

Run sequentially on two RTX A5000 GPUs (sm_86), adaptive then fixed per GPU,
with a 600-second cap per run:

```sh
python3 diffeqgpu/tools/run-gpus.py diffeqgpu/bin/lv-sweep lv-cut
python3 diffeqgpu/tools/compare.py lv-cut
```

Each run checks 4096 trajectories. Adaptive output must be byte-identical to
its reference CSV; fixed output must have finite values, matching IDs/parameters
and maximum absolute endpoint error at most 3e-4. Validated fixed error is
0.0002729 on both GPUs. References and the four validated CSVs are checked in
under `diffeqgpu/reference/` and `diffeqgpu/results/`, so the comparison can
also be rerun without Julia or a GPU. Recaptured cubins are retained unchanged;
PTX text has normalized source paths. Historical image sizes and hashes are
recorded in `diffeqgpu/logs/cubins.json`.
