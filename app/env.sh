#!/usr/bin/env bash
# Shared settings for the build/run scripts: the shared depot (~/.julia) as is, the juliaup
# 1.13 channel, and the sealed environment in work/environment (override with PROJECT).
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_NUM_THREADS=1 JULIA_PKG_PRECOMPILE_AUTO=0
read -r -a JULIA <<<"${JULIA:-julia +1.13}"
PROJECT=${PROJECT:-$ROOT/work/environment}
