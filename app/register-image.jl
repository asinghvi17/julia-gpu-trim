using TOML
function registered_image(F, TT, stem)
    meta = TOML.parsefile(joinpath(@__DIR__, stem * "-meta.toml"))
    image = read(joinpath(@__DIR__, stem * ".cubin"))
    # CUT-only setup retains its original constructor; S8 requires capture metadata.
    isdefined(CUDA, :AOTCompatibilityError) || return CUDA.AOTImage(F, TT, image)
    toolkit = VersionNumber(meta["capture_ptxas"])
    Base.thisminor(toolkit) == VersionNumber(meta["capture_toolkit"]) ||
        error("Capture toolkit and ptxas metadata disagree")
    CUDA.AOTImage(F, TT, image;
                  toolkit,
                  min_capability=VersionNumber(meta["min_compute_capability"]))
end
