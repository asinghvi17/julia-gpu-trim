include("p2-release-failure.jl")
include("stubs.jl")
# Local deployment only; the bundle uses JuliaC's relocatable artifact setup.
let A = Base.root_module(Base.PkgId(Base.UUID("56f22d72-fd6d-98f1-02f0-08ddc0907c33"), "Artifacts"))
    A.ARTIFACTS_DIR_OVERRIDE[] = joinpath(first(Base.DEPOT_PATH), "artifacts")
end
