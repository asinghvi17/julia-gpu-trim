# Keep the full error probe's compilation graph, then run with --cache-only.
# This exits after its AOTCacheMiss check, before allocation or driver/context use.
include("../../app/p2-errors-local.jl")
