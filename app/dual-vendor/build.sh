#!/usr/bin/env bash
# Serial, non-bundled safe-trim build. No artifact bundle is retained or created.
set -uo pipefail
APP=$(cd -- "$(dirname -- "$0")" && pwd)
PROJECT=${PROJECT:?set PROJECT to the reconstructed sealed environment}
# An explicit executable supports hosts without the juliaup PATH launcher.
JULIA_CMD=(julia +1.13)
if [[ -n ${JULIA:-} ]]; then
    JULIA_CMD=("$JULIA")
fi
BUILD_ROOT=${BUILD_ROOT:-${TMPDIR:-/tmp}/dual-build}
LOG_ROOT=${LOG_ROOT:-${TMPDIR:-/tmp}/dual-logs}
export JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_NUM_THREADS=1 JULIA_PKG_PRECOMPILE_AUTO=0
# Additional precaution; the package guard and extension preferences prevent
# build-time native handles independently. Set 0 only to validate those fixes.
if [[ ${DUAL_BUILD_MASK_GPUS:-1} == 0 ]]; then
    unset CUDA_VISIBLE_DEVICES HIP_VISIBLE_DEVICES ROCR_VISIBLE_DEVICES
else
    export CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1
fi
mkdir -p "$BUILD_ROOT" "$LOG_ROOT"
while [[ $(awk '/MemAvailable:/ {print $2}' /proc/meminfo) -lt 6291456 ]]; do
    echo 'Waiting for 6 GiB available memory'
    sleep 30
done
cd "$BUILD_ROOT"
timeout 40m "${JULIA_CMD[@]}" --startup-file=no --project="$PROJECT" -e 'using JuliaC; JuliaC.main(ARGS)' -- \
    --output-exe dual-gpu --experimental --trim=safe --project "$PROJECT" "$APP/dual.jl" \
    > "$LOG_ROOT/build.log" 2>&1
code=$?
python3 "$APP/../../amd/app/summarize.py" "$LOG_ROOT/build.log" dual-gpu "$code" "$LOG_ROOT/build-results.txt"
exit "$code"
