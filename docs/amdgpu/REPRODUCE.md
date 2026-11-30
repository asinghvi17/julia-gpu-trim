# Reproduce the AMDGPU gfx1200 profile

Run from the repository root with Julia **1.13.4**, selected by `julia +1.13`
from PATH. Use the default shared Julia depot. Run builds sequentially with one
precompile task. This profile requires a gfx1200 GPU for native execution;
capture itself uses a synthetic target with no visible device.

## Set up and capture

Choose a fresh source root; setup refuses to overwrite package sources. It
installs the pinned releases listed in `amd/app/setup.jl`, applies
CUT-01/02/03/06 from `patches/cuda/` and AMD-04/05 from `patches/amdgpu/`,
and creates sealed and JIT environments.

```sh
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 julia +1.13 --startup-file=no amd/app/setup.jl "$TMPDIR/amd-source"
env JULIA_NUM_PRECOMPILE_TASKS=1 JULIA_PKG_PRECOMPILE_AUTO=0 HIP_VISIBLE_DEVICES=-1 ROCR_VISIBLE_DEVICES=-1 julia +1.13 --startup-file=no --project="$TMPDIR/amd-source/jit-env" amd/app/capture.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 julia +1.13 --startup-file=no --project="$TMPDIR/amd-source/environment" amd/app/assemble.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 julia +1.13 --startup-file=no --project="$TMPDIR/amd-source/environment" amd/app/set-provider.jl artifact
```

Nine shipped hsaco images cover vector add and four finite launch modes each
for KA saxpy and broadcast. Capture rejects hostcalls and relocations; all current
exception-site lists are empty. Their zero counts are retained in TOML; serialized
empty Julia vectors are omitted to keep all non-kernel files textual.
Registration reconstructs a typed empty vector, and capture rejects nonempty sites
until explicit enrollment is added. The registry checks ELF type, AMDGPU machine,
gfx1200 flags, mangled signature and entry. Image checksums are in
`amd/app/images/SHA256SUMS`.

## Build and execute

`build.sh` uses the stock JuliaC CLI, `--experimental --trim=safe`,
`timeout 40m` and one precompile task. It writes raw logs to task scratch and
small summaries to `amd/logs/`. Set PROJECT to the sealed environment:

```sh
export PROJECT="$TMPDIR/amd-source/environment"
bash amd/app/build.sh vadd-sealed
bash amd/app/build.sh ka-sealed
bash amd/app/build.sh broadcast-sealed
bash amd/app/build.sh all-sealed
bash amd/app/build.sh errors-sealed
bash amd/app/build.sh lifecycle-sealed
bash amd/app/build.sh negative-control
```

The first six must build at **0 errors / 0 warnings**. The negative control
must fail verification (validated result: 4 errors / 0 warnings).
Default executables are under `$TMPDIR/amd/build/<label>/<program>`;
BUILD_ROOT and LOG_ROOT can override scratch locations.

For each of the six successful executables, run both checks below (shown for
the combined program). The runner requires exit zero and empty stderr:

```sh
python3 amd/app/run.py "$TMPDIR/amd/build/all-sealed/all-sealed"
python3 amd/app/run.py --empty-depot "$TMPDIR/amd/build/all-sealed/all-sealed"
env JULIA_NUM_PRECOMPILE_TASKS=1 julia +1.13 --startup-file=no --project="$PROJECT" amd/app/test-cache.jl
env JULIA_NUM_PRECOMPILE_TASKS=1 julia +1.13 --startup-file=no --project="$TMPDIR/amd-source/jit-env" amd/app/test-jit.jl
```

The empty-depot option changes only the native child's environment; Julia setup
and builds use the shared installation. Artifact HIP is the quiet validated
provider. Selecting `system` with set-provider.jl requires rebuilding and may
emit the shutdown warning described in REPORT.md. Native libraries remain bound
at build time; these are local executables, with no relocation claim.
New kernel signatures/options or another GPU architecture require recapture,
enrollment and revalidation. No native executable is included in the repository.
