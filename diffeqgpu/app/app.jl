include("register.jl")
include("stubs.jl")
include("distributed-monitor.jl")
# Local deployment root; bundles use bundle-artifacts.jl instead.
let A = Base.root_module(Base.PkgId(Base.UUID("56f22d72-fd6d-98f1-02f0-08ddc0907c33"), "Artifacts"))
    artifact_root = joinpath(first(Base.DEPOT_PATH), "artifacts")
    @eval A begin
        init_lv_artifacts() = $artifact_root
        const lv_artifacts = Base.OncePerProcess{String}(init_lv_artifacts)
        function __init__()
            _artifacts_world_age[] = Base.get_world_counter()
            ARTIFACTS_DIR_OVERRIDE[] = lv_artifacts()
            nothing
        end
    end
end
function (@main)(args::Vector{String})::Cint
    return LVSweep.main(args)
end
