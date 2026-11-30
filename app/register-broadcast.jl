isdefined(@__MODULE__, :VADD_ARRAY_TYPE) || include("register-resources.jl")
using GPUArrays, KernelAbstractions
isdefined(@__MODULE__, :null_device_vector) || include("ka-signature.jl")
include("broadcast-signature.jl")
const BC_DESC = broadcast_aot_signature()
const BC_F = typeof(BC_DESC.f)
const BC_TT = BC_DESC.tt
const BC_OPTIONS = BC_DESC.options
const BC_IMAGE = CUDA.AOTImage(BC_F, BC_TT, read(joinpath(@__DIR__, "broadcast.cubin")))
function CUDA.aot_image(::Type{BC_F}, ::Type{BC_TT}, options::typeof(BC_OPTIONS))
    options == BC_OPTIONS || throw(CUDA.AOTCacheMiss(BC_F, BC_TT, options))
    return BC_IMAGE
end
