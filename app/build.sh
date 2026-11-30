#!/usr/bin/env bash
# Build one program with the stock JuliaC CLI, --trim=safe, into $BUILD_ROOT/<label>/.
#   build.sh <program> [label]
# Environment: JULIA (default `julia +1.13`, the juliaup channel), PROJECT (the sealed
# environment; default work/environment), BUILD_ROOT, LOG_ROOT. The shared depot
# (~/.julia) is used as is. Exit code is JuliaC's; the verifier log is $LOG_ROOT/<label>.log.
set -uo pipefail
HERE=$(cd -- "$(dirname -- "$0")" && pwd)
PROGRAM=${1:?program}
LABEL=${2:-$PROGRAM}
read -r -a JULIA <<<"${JULIA:-julia +1.13}"
PROJECT=$(cd -- "${PROJECT:-$HERE/../work/environment}" && pwd)
BUILD_ROOT=${BUILD_ROOT:-$HERE/../build}
LOG_ROOT=${LOG_ROOT:-$HERE/../logs}
export JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_NUM_THREADS=1 JULIA_PKG_PRECOMPILE_AUTO=0
mkdir -p "$BUILD_ROOT/$LABEL" "$LOG_ROOT"
LOG="$LOG_ROOT/$LABEL.log"
start=$(date +%s)
# JuliaC writes the executable (a bare name) into the current directory.
(cd "$BUILD_ROOT/$LABEL" && timeout 40m "${JULIA[@]}" --startup-file=no --project="$PROJECT" -e 'using JuliaC; JuliaC.main(ARGS)' -- \
    --output-exe "$PROGRAM" --experimental --trim=safe \
    --project "$PROJECT" "$HERE/$PROGRAM.jl") > "$LOG" 2>&1
code=$?
end=$(date +%s)
# The verifier prints "Trim verify finished with N errors, M warnings." only when N+M > 0.
summary=$(grep -o 'Trim verify finished with [0-9]* errors\?, [0-9]* warnings\?' "$LOG" | tail -1)
if [[ -n $summary ]]; then
    errors=$(sed -E 's/.*with ([0-9]+) error.*/\1/' <<<"$summary"); warnings=$(sed -E 's/.*, ([0-9]+) warning.*/\1/' <<<"$summary")
else
    errors=0; warnings=0
fi
printf 'exit=%s errors=%s warnings=%s seconds=%s\n' "$code" "$errors" "$warnings" $((end-start)) | tee "$LOG.exit"
exit "$code"
