#!/usr/bin/env bash
# One stock JuliaC build; raw diagnostics remain in task scratch.
set -uo pipefail
APP=$(cd -- "$(dirname -- "$0")"
pwd)
PROGRAM=${1:?program name}
LABEL=${2:-$PROGRAM}
PROJECT=${PROJECT:?set PROJECT to the chosen environment}
BUILD_ROOT=${BUILD_ROOT:-$TMPDIR/amd/build}
LOG_ROOT=${LOG_ROOT:-$TMPDIR/amd/logs}
SUMMARY_ROOT=${SUMMARY_ROOT:-$APP/../logs}
export JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_NUM_THREADS=1 JULIA_PKG_PRECOMPILE_AUTO=0
mkdir -p "$BUILD_ROOT/$LABEL" "$LOG_ROOT" "$SUMMARY_ROOT"
cd "$BUILD_ROOT/$LABEL"
timeout 40m julia +1.13 --startup-file=no --project="$PROJECT" -e 'using JuliaC; JuliaC.main(ARGS)' -- --output-exe "$PROGRAM" --experimental --trim=safe --project "$PROJECT" "$APP/$PROGRAM.jl" > "$LOG_ROOT/$LABEL.log" 2>&1
code=$?
python3 "$APP/summarize.py" "$LOG_ROOT/$LABEL.log" "$LABEL" "$code" "$SUMMARY_ROOT/build-results.txt"
exit "$code"
