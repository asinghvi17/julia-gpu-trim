include("signatures.jl")
using TOML
using GPUCompiler

# Registration happens while building, before the host image is trimmed.
for desc in signatures()
    meta = TOML.parsefile(joinpath(@__DIR__, "images", desc.label*".toml"))
    # This delivered profile has no exception sites; keep metadata as text only.
    meta["exception_sites"] == 0 || error("Nonempty exception sites require explicit enrollment")
    image = AMDGPU.Compiler.AOTImage(typeof(desc.f), desc.tt,
        read(joinpath(@__DIR__, "images",desc.label*".hsaco")), meta["entry"], meta["arch"],
        GPUCompiler.ExceptionSite[])
    F, TT = typeof(desc.f), desc.tt
    key = AMDGPU.Compiler.aot_options(desc.options)
    @eval AMDGPU.Compiler function aot_image(::Type{$F}, ::Type{$TT}, options::$(typeof(key)))
        options == $key || throw(AOTCacheMiss($F, $TT, options))
        return $image
    end
end
