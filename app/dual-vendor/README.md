# Dual-vendor AOT executable

This application embeds sm_86 cubins and gfx1200 hsacos. It prefers NVIDIA,
then probes AMD, then exits zero if neither has a compatible device.
Both branches use concrete calls: no runtime Julia GPU compiler or dynamic
backend dispatch. NVIDIA ordinal zero must have major 8 and capability >= 8.6
(the cubin's same-major rule). AMD ordinal zero must have base ISA gfx1200.
An incompatible NVIDIA falls through to AMD without launching a kernel; when
NVIDIA is selected HIP is never initialized. If neither matches, stdout is:

```text
no compatible NVIDIA device (requires major 8, capability >= 8.6)
no compatible AMD device (requires gfx1200)
```

This is a clean exit zero; kernel/check failures return nonzero (1–11).
Unenrolled kernels still fail with typed cache misses.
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
`tests/run.py --vendor amd` runs the AMD suite, including visibility inheritance;
`--hip-provider /path/to/libamdhip64.so.7` selects the real provider explicitly.
The harness clears inherited visibility and test variables, sets CUDA/HIP/ROCR
masks per case, and requires exact stdout including the final newline.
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

The earlier masked build passed native AMD execution on homebox with Julia
1.13.4 and artifact HIP 7.17.26434; the current fixes need the homebox
revalidation specified in the report. Run with
`CUDA_VISIBLE_DEVICES="" HIP_VISIBLE_DEVICES=0` and require `backend: AMD gfx1200`,
the final AMD PASS line, exit zero and empty stderr. Explicit HIP visibility
matters: HIP honors CUDA_VISIBLE_DEVICES when HIP_VISIBLE_DEVICES is unset.
An unavailable or incompatible HIP provider returns `no compatible AMD device
(requires gfx1200)`, which is not AMD kernel
validation. These are non-bundled executables; matching Julia runtime libraries
and any recorded native dependencies must be installed on the destination.
See `docs/DUAL-report.md` for exact measured dependencies and results.

To validate without build masks, repeat the build with
`DUAL_BUILD_MASK_GPUS=0`, distinct `BUILD_ROOT`/`LOG_ROOT`, and repeat the native
suite against that executable. This option unsets all three visibility masks;
the default remains masked. Homebox must run both builds with the real artifact
HIP provider available; the NVIDIA host cannot validate real AMD allocations.
The report gives the complete current homebox commands.

For architecture/fallback tests, compile `tests/probe-hip.c` as
`$TMPDIR/hip-probe/libamdhip64.so.7` and pass `--hip-probe-dir "$TMPDIR/hip-probe"`
to the harness. This fake provider traces loading and probing and reports an
unsupported gfx1100 ISA. NVIDIA runs require no HIP load at all; fallback runs
require a property query and clean exit zero. `DUAL_TEST_UNSUPPORTED_NVIDIA=1`
and `DUAL_TEST_UNSUPPORTED_AMD=1` can only reject a device, never accept an
incompatible architecture. They exist only to test fallback paths.
