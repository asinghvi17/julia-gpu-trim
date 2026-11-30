# Application deployment bootstrap for JuliaC's standard bundle layout. This runs
# before dependent JLL initializers and works even when JULIA_DEPOT_PATH is empty.
let A = Base.root_module(Base.PkgId(Base.UUID("56f22d72-fd6d-98f1-02f0-08ddc0907c33"), "Artifacts"))
    @eval A begin
        init_sealed_bundle_artifacts() =
            normpath(joinpath(Sys.BINDIR, "..", "share", "julia", "artifacts"))
        const sealed_bundle_artifacts = Base.OncePerProcess{String}(init_sealed_bundle_artifacts)
        function __init__()
            _artifacts_world_age[] = Base.get_world_counter()
            ARTIFACTS_DIR_OVERRIDE[] = sealed_bundle_artifacts()
            nothing
        end
    end
end
