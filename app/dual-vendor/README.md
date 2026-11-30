# Dual-vendor AOT executable

This application embeds sm_86 cubins and gfx1200 hsacos. It prefers NVIDIA,
then probes AMD, then prints `no AMD device` and exits zero if neither exists.
Both branches use concrete calls: no runtime Julia GPU compiler or dynamic
backend dispatch. Wrong architectures and unenrolled kernels fail explicitly.
The kernel definitions come from the existing single-vendor applications;
`lanes.jl` keeps their namespaces identical during capture and registration.

Run commands sequentially from the repository root. Use `julia +1.13` from
PATH and the shared default depot. `Project.toml` lists the app dependencies;
setup creates the actual patched sealed/JIT projects under a fresh source root
and pins the validated releases. Never instantiate the unpatched app project
as the sealed build environment.

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no app/dual-vendor/setup.jl "$TMPDIR/dual-source"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project="$TMPDIR/dual-source/jit-env" app/dual-vendor/capture.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 CUDA_VISIBLE_DEVICES=-1 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project="$TMPDIR/dual-source/environment" app/dual-vendor/test-cache.jl
env PROJECT="$TMPDIR/dual-source/environment" bash app/dual-vendor/build.sh
cc -shared -fPIC -o "$TMPDIR/hide-drivers.so" app/dual-vendor/tests/hide-drivers.c -ldl
python3 app/dual-vendor/tests/run.py "$TMPDIR/dual-build/dual-gpu" "$TMPDIR/hide-drivers.so" "$TMPDIR/dual-runs.json"
```

Builds use stock JuliaC, `--experimental --trim=safe`, one precompile task and
a 40-minute cap. The build script waits until Linux `MemAvailable` is at least
6 GiB. It creates no `--bundle` output. Keep only one build/precompile active.
Tests reject native stderr even when the executable exits zero.
DUAL-01 makes sealed `AMDGPU.functional()` false during image generation;
`OncePerProcess` discards that result before runtime. Setup also disables AK's
`AMDGPUExt` precompile workload by UUID, as for `CUDACoreExt`. These package and
preference fixes prevent native AMD pool/context/device/stream state from being
serialized. Such stale pool handles caused `hipMemPoolGetAttribute` to return
`hipErrorInvalidValue` on the first runtime allocation. The build still hides
both vendors as an additional precaution. Setup pins AcceleratedKernels 0.5.14,
Preferences 1.6.1 and KernelInterface 0.4.7 along with the GPU packages.
`hide-drivers.c` is test-only loader fault injection; it is never linked into
the executable. The normal hidden-CUDA run also probes the real missing HIP
provider on this NVIDIA host.

The runtime HIP provider is the compile-time soname `libamdhip64.so.7`.
Use homebox's quiet artifact HIP provider by adding the directory reported by
`ROCm_Runtime.libamdhip64` to `LD_LIBRARY_PATH`; AMD's earlier validation found
shutdown warnings with system HIP 7.1.52801. The executable does not discover
or download ROCm. To select a different soname or absolute provider, change
the `sealed_hip_library` preference and rebuild.

Native AMD execution passes on homebox with Julia 1.13.4 and artifact HIP
7.17.26434; see the report for results and the build fix above. Run with
`CUDA_VISIBLE_DEVICES="" HIP_VISIBLE_DEVICES=0` and require `backend: AMD gfx1200`,
the final AMD PASS line, exit zero and empty stderr. Explicit HIP visibility
matters: this provider inherits an empty CUDA mask when the HIP mask is unset.
An unavailable HIP provider returns `no AMD device`, which is not AMD kernel
validation. These are non-bundled executables; matching Julia runtime libraries
and any recorded native dependencies must be installed on the destination.
See `docs/DUAL-report.md` for exact measured dependencies and results.
