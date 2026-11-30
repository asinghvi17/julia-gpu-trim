# Programs and sealed registrations

`kernels.jl` contains ordinary AMDGPU programs: ROCArray allocation and `@roc`
vadd, KA saxpy on ROCBackend, and fused broadcast. CPU arrays provide exact
expected results. The plain entry points run in normal Julia; the `-sealed`
entry points add build-time image registration and unused compiler/JLL init stubs.

The five required programs are `vadd`, `ka`, `broadcast`, `all`, and `errors`.
`lifecycle-sealed` additionally checks GC release of an abandoned allocation and
a kernel on a temporary stream. `negative-control` deliberately contains an
unresolved dynamic call and must fail safe trimming.

`signatures.jl` computes exact converted kernel types from null device arrays.
`capture.jl` compiles and links them offline for gfx1200. `assemble.jl` validates
the registrations and writes image hashes. `register.jl` embeds the bytes and
adds exact cache methods; misses never compile. Registrations are specific to
the pinned packages, callable definitions, argument types and options.

The final AMD lifecycle needs no app-side resource-kind registry: typed storage
callbacks and the existing concrete stream/module finalizers passed the GC and
stream probes. The larger queue/enrollment prototype was removed by ablation.

`set-provider.jl` chooses a compile-time HIP provider. `build.sh` builds one
program under safe trimming. `run.py` checks native exit status and stderr;
`--empty-depot` applies only to the native executable, without creating a depot.
`test-cache.jl` checks registration and typed miss behavior without GPU context
creation. See ../../docs/amdgpu/REPRODUCE.md for the exact commands and deployment limits.
