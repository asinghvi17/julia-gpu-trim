# Combined sealed CUDA + AMDGPU profile

Start with the main-branch pins and apply all CUT-01..06 patches from `../cuda/`,
then AMD-04/05 from `../amdgpu/`. The four shared CUT patches apply once.
All eight (CUT + AMD) apply cleanly together, then DUAL-01 makes nine;
no rebasing or replacement is needed.
Apply the additional patches here last, using `git apply --check` first.
`app/dual-vendor/setup.jl` reconstructs and checks this order.

DUAL-01 changes AMDGPU's no-argument `functional()` and `functional(:hip)` only
in sealed mode. The fixed HIP library must load, export `hipInit` and
`hipGetDeviceCount` and `hipGetDevicePropertiesR0600`, initialize successfully
and report ordinal zero with a gfx1200 base ISA (feature suffixes are allowed).
Missing libraries, symbols, drivers and devices return false quietly. The result
is process-local lazy state. JIT checks retain their original behavior.
During image generation the probe returns false before loading HIP.
`OncePerProcess` discards this build-time value. Setup also disables AK's
`AMDGPUExt` workload through its extension UUID and local preferences, preventing
native pool/context/device/stream state from entering the image even with
visible GPUs. Build visibility masks remain an additional precaution.
No compiler, context, allocation, provider discovery or dynamic Julia dispatch
is needed by the sealed probe. HIP is retained after loading, matching the
normal ccall loader's library lifetime.

The executable chooses NVIDIA first, then AMD through direct concrete calls.
AMDGPU's original `functional()` requires compiler/device-library availability,
which does not describe an AOT-only executable; AMD-04 also deliberately skips
the JIT initialization that populates those flags. The new probe addresses both.
CUDA first uses `has_cuda_gpu()`, then checks ordinal zero against the enrolled
sm_86 cubin: major 8 and capability >= 8.6. An unsupported NVIDIA falls through
to AMD; an unsupported AMD returns false quietly. Selecting NVIDIA never calls
the HIP probe. No compatible vendor is a clean exit zero with explicit required
architecture messages.

AMD-05 binds `libamdhip64.so.7` at compile time by default. Homebox must provide
that soname (or expose its artifact HIP directory through `LD_LIBRARY_PATH`).
This avoids embedding this build host's artifact HIP path in the executable.
The active HIP library and its native dependencies are never stubbed.
Unused compiler/JLL initialization uses the existing AMD app's stubs, which
also cover CUDA's unused POCL dependency chain.

See `docs/DUAL-report.md` for measured capture, trim and runtime results and
the deployment limits of the non-bundled executable.
