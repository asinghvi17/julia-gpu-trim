#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/env.sh"
program=${1:-p2-ka}
label=${2:-bundle-ka}
bundle="$ROOT/outputs/$label"
mkdir -p "$ROOT/build" "$ROOT/logs"
cd "$ROOT/build"
set +e
timeout 40m "${JULIA[@]}" --startup-file=no --project="$PROJECT" -e 'using JuliaC; JuliaC.main(ARGS)' -- \
    --output-exe "$program-bundled" --bundle "$bundle" --bundle-lazy-artifacts \
    --experimental --trim=safe --project "$PROJECT" "$ROOT/app/$program-bundle.jl" \
    > "$ROOT/logs/$label.log" 2>&1
code=$?
printf '%s\n' "$code" > "$ROOT/logs/$label.log.exit"
exit "$code"
