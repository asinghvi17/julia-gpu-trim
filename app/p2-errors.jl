using CUDACore, GPUCompiler
const CUDA = CUDACore
include("kernels.jl")
include("register-cache.jl")
function @main(args::Vector{String})::Cint
    # An unsupported request fails before any context or compiler lookup.
    try
        CUDA.cufunction(vadd!, VADD_TT; maxregs=32)
        return 1
    catch err
        err isa CUDA.AOTCacheMiss || return 2
    end
    # S8's negative compatibility paths remain typed and trim-safe. CUT-only CI
    # must exclude these calls at build time: it does not define the S8 API.
    @static if isdefined(CUDA, :AOTCompatibilityError)
        for (driver, cap) in ((v"12.9", v"8.6"), (v"13.4", v"8.0"))
            try
                CUDA.check_aot_compatibility(VADD_IMAGE, driver, cap)
                return 11
            catch err
                err isa CUDA.AOTCompatibilityError || return 12
                io = IOBuffer()
                showerror(io, err)
                occursin("Incompatible sealed CUDA image", String(take!(io))) || return 13
            end
        end
    end
    isempty(VADD_IMAGE.kernels) || return 5
    # Driver-free CI can validate the same miss path before the first GPU use.
    "--cache-only" in args && return 0
    x = CuArray{Float32}(undef, 1)
    try
        CUDA.@cuda threads=0 blocks=1 vadd!(x,x,x,1)
        return 6
    catch err
        # the driver's INVALID_VALUE is diagnosed, like in the JIT
        err isa ErrorException || return 7
        err.msg isa String || return 8
        occursin("Block dimensions", err.msg::String) || return 9
        occursin("not positive", err.msg::String) || return 10
    end
    return 0
end
