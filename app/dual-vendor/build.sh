#!/usr/bin/env bash
# Serial, non-bundled safe-trim build. No artifact bundle is retained or created.
set -uo pipefail
APP=$(cd -- "$(dirname -- "$0")"
pwd)
PROJECT=${PROJECT:?set PROJECT to the reconstructed sealed environment}
BUILD_ROOT=${BUILD_ROOT:-$TMPDIR/dual-build}
LOG_ROOT=${LOG_ROOT:-$TMPDIR/dual-logs}
export JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_NUM_THREADS=1 JULIA_PKG_PRECOMPILE_AUTO=0
# Dependency precompile workloads must not create native GPU handles in the
# output image. In particular, AcceleratedKernels probes AMDGPU.functional().
export CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1
mkdir -p "$BUILD_ROOT" "$LOG_ROOT"
while [[ $(awk '/MemAvailable:/ {print $2}' /proc/meminfo) -lt 6291456 ]]; do
    echo 'Waiting for 6 GiB available memory'
    sleep 30
done
cd "$BUILD_ROOT"
timeout 40m julia +1.13 --startup-file=no --project="$PROJECT" -e 'using JuliaC; JuliaC.main(ARGS)' -- \
    --output-exe dual-gpu --experimental --trim=safe --project "$PROJECT" "$APP/dual.jl" \
    > "$LOG_ROOT/build.log" 2>&1
code=$?
python3 "$APP/../../amd/app/summarize.py" "$LOG_ROOT/build.log" dual-gpu "$code" "$LOG_ROOT/build-results.txt"
exit "$code"
