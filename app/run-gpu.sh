#!/usr/bin/env bash
# Run the programs as ordinary Julia scripts in the sealed environment (no arguments), or
# the explicitly supplied trimmed binaries. Logs go to logs/gpu<device>-<name>.log.
set -euo pipefail
source "$(dirname -- "$0")/env.sh"
mkdir -p "$ROOT/logs"
export CUDA_VISIBLE_DEVICES=${CUDA_VISIBLE_DEVICES:-0}
if (( $# )); then
    for binary in "$@"; do
        label=$(basename -- "$binary")
        log="$ROOT/logs/gpu${CUDA_VISIBLE_DEVICES}-$label.log"
        set +e
        timeout 120 "$binary" > "$log" 2>&1
        result=$?
        set -e
        printf '%s\n' "$result" > "$log.exit"
        cat "$log"
        (( result == 0 )) || exit "$result"
    done
else
    for program in p2-aot p2-ka p2-broadcast p2-all p2-errors p2-release-failure; do
        log="$ROOT/logs/gpu${CUDA_VISIBLE_DEVICES}-$program-julia.log"
        set +e
        timeout 120 "${JULIA[@]}" --startup-file=no --project="$PROJECT" "$ROOT/app/$program.jl" > "$log" 2>&1
        result=$?
        set -e
        printf '%s\n' "$result" > "$log.exit"
        cat "$log"
        (( result == 0 )) || exit "$result"
        echo "$program: PASS"
    done
fi
