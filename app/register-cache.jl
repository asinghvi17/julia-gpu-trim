isdefined(@__MODULE__, :registered_image) || include("register-image.jl")
isdefined(@__MODULE__, :VADD_ARRAY_TYPE) || include("register-resources.jl")
# Build-time registration for the sealed vadd application. No runtime file IO.
const VADD_T = CUDA.CuDeviceVector{Float32,CUDA.AS.Global}
const VADD_TT = Tuple{VADD_T,VADD_T,VADD_T,Int}
# Match the ABI sizes encoded in the captured PTX parameter declarations.
@assert Base.aligned_sizeof(CUDA.KernelState) == 16
@assert Base.aligned_sizeof(VADD_T) == 32
# (the cubin's entry name and SM version are checked against the signature)
const VADD_IMAGE = registered_image(typeof(vadd!), VADD_TT, "vadd")
CUDA.aot_image(::Type{typeof(vadd!)}, ::Type{VADD_TT}, ::NamedTuple{(),Tuple{}}) = VADD_IMAGE
