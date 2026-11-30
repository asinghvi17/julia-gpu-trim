using GPUCompiler, TOML
const NV_ARRAY = NvidiaLane.CUDA.CuArray{Float32,1,NvidiaLane.CUDA.DeviceMemory}
NvidiaLane.CUDA.aot_extra_kinds() = NvidiaLane.CUDA.aot_array_kinds(NV_ARRAY)
for desc in NvidiaLane.signatures()
    C = NvidiaLane.CUDA
    F, TT = typeof(desc.f), desc.tt
    key = C.aot_options(desc.options)
    image = C.AOTImage(F, TT, read(joinpath(@__DIR__, "images", desc.label * ".cubin")))
    @eval C function aot_image(::Type{$F}, ::Type{$TT}, options::$(typeof(key)))
        options == $key || throw(AOTCacheMiss($F, $TT, options))
        return $image
    end
end
for desc in AmdLane.signatures()
    C = AmdLane.AMDGPU.Compiler
    F, TT = typeof(desc.f), desc.tt
    key = C.aot_options(desc.options)
    meta = TOML.parsefile(joinpath(@__DIR__, "images", "amd-" * desc.label * ".toml"))
    meta["exception_sites"] == 0 || error("Exception sites are not enrolled")
    image = C.AOTImage(F, TT, read(joinpath(@__DIR__, "images", "amd-" * desc.label * ".hsaco")),
        meta["entry"], meta["arch"], GPUCompiler.ExceptionSite[])
    @eval C function aot_image(::Type{$F}, ::Type{$TT}, options::$(typeof(key)))
        options == $key || throw(AOTCacheMiss($F, $TT, options))
        return $image
    end
end
