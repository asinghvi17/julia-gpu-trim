#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/env.sh"
program=${1:-p2-ka}
label=${2:-bundle-ka}
bundle="$ROOT/outputs/$label"
case ${BUNDLE_ARTIFACTS:-all} in
    all) artifact_flags=(--bundle-lazy-artifacts) ;;
    none) artifact_flags=(--bundle-no-artifacts) ;;
    *) echo 'BUNDLE_ARTIFACTS must be all or none' >&2; exit 2 ;;
esac
mkdir -p "$ROOT/build" "$ROOT/logs"
cd "$ROOT/build"
set +e
start=$(date +%s)
# JuliaC verbose commands print their full child environment. Pass only build inputs.
# Julia uses its shared default depot; no depot override is introduced here.
env -i HOME="$HOME" PATH="$PATH" TMPDIR="${TMPDIR:-/tmp}" LANG="${LANG:-C.UTF-8}" \
    JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_NUM_THREADS=1 JULIA_PKG_PRECOMPILE_AUTO=0 \
    timeout 40m "${JULIA[@]}" --startup-file=no --project="$PROJECT" -e 'using JuliaC; JuliaC.main(ARGS)' -- \
    --output-exe "$program-bundled" --bundle "$bundle" "${artifact_flags[@]}" \
    --verbose --experimental --trim=safe --project "$PROJECT" "$ROOT/app/$program-bundle.jl" \
    > "$ROOT/logs/$label.log" 2>&1
code=$?
printf '%s\n' "$code" > "$ROOT/logs/$label.log.exit"
summary=$(grep -o 'Trim verify finished with [0-9]* errors\?, [0-9]* warnings\?' "$ROOT/logs/$label.log" | tail -1)
errors=unknown; warnings=unknown
if [[ -n $summary ]]; then
    errors=$(sed -E 's/.*with ([0-9]+) error.*/\1/' <<<"$summary")
    warnings=$(sed -E 's/.*, ([0-9]+) warning.*/\1/' <<<"$summary")
fi
printf 'exit=%s errors=%s warnings=%s seconds=%s\n' "$code" "$errors" "$warnings" "$(($(date +%s)-start))" \
    | tee "$ROOT/logs/$label.result"
exit "$code"
