using Pkg
# Paths in [sources] participate in Julia 1.13's project hash. Relocation changes only
# that hash; keep all dependency records from the supplied phase-2 manifest intact.
env = Pkg.Types.EnvCache()
env.manifest.other["project_hash"] = Pkg.Types.project_resolve_hash(env, VERSION)
Pkg.Types.write_manifest(env)
Pkg.instantiate(; allow_autoprecomp=false)
@assert only(d for d in values(Pkg.dependencies()) if d.name == "DiffEqGPU").version == v"3.21.6"
println("Pinned phase-2 environment instantiated; dependency versions unchanged")
