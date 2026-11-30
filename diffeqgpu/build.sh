#!/usr/bin/env bash
# Serial stock JuliaC safe build. Raw diagnostics remain task-local, not in diffeqgpu/logs.
set -euo pipefail
ROOT=$(pwd)
PROJECT="$ROOT/diffeqgpu/environment"
BUILD="$TMPDIR/lv-build"
LOG="$TMPDIR/lv-safe.log"
export JULIA_NUM_PRECOMPILE_TASKS=1
export JULIA_NUM_THREADS=1
export JULIA_PKG_PRECOMPILE_AUTO=0
mkdir -p "$BUILD" "$ROOT/diffeqgpu/bin" "$ROOT/diffeqgpu/logs"
cd "$BUILD"
start=$SECONDS
set +e
timeout 40m julia +1.13 --startup-file=no --project="$PROJECT" \
    -e 'using JuliaC; JuliaC.main(ARGS)' -- \
    --output-exe lv-sweep --experimental --trim=safe \
    --project "$PROJECT" "$ROOT/diffeqgpu/app/app.jl" > "$LOG" 2>&1
code=$?
set -e
python3 - "$LOG" "$ROOT/diffeqgpu/logs/build.txt" "$code" "$((SECONDS-start))" <<'PY'
from pathlib import Path
import re,sys
raw=Path(sys.argv[1]).read_text()
matches=re.findall(r'Trim verify finished with (\d+) errors?, (\d+) warnings?',raw)
counts=matches[-1] if matches else (("0","0") if sys.argv[3]=="0" else ("unmeasured","unmeasured"))
text=f"stock_juliac --experimental --trim=safe: exit={sys.argv[3]} errors={counts[0]} warnings={counts[1]} seconds={sys.argv[4]}\n"
Path(sys.argv[2]).write_text(text)
print(text,end="")
PY
if [[ "$code" -ne 0 ]]; then
    exit "$code"
fi
cp lv-sweep "$ROOT/diffeqgpu/bin/lv-sweep"
stat --printf='binary_bytes=%s\n' "$ROOT/diffeqgpu/bin/lv-sweep" >> "$ROOT/diffeqgpu/logs/build.txt"
