isdefined(@__MODULE__, :registered_image) || include("register-image.jl")
isdefined(@__MODULE__, :VADD_ARRAY_TYPE) || include("register-resources.jl")
# Registration happens while loading/building the sealed application, with no GPU.
isdefined(@__MODULE__, :null_device_vector) || include("ka-signature.jl")
const KA_OBJ = ka_saxpy!(CUDABackend(), 256)
const KA_NULL = null_device_vector(Float32, 1024)
const KA_DESC = CUDA.aot_signature(KA_OBJ, (KA_NULL, 2.0f0, KA_NULL); ndrange=1024)
const KA_TT = KA_DESC.tt
const KA_OPTIONS = KA_DESC.options
const KA_IMAGE = registered_image(typeof(KA_DESC.f), KA_TT, "ka-saxpy")
function CUDA.aot_image(::Type{typeof(KA_DESC.f)}, ::Type{KA_TT}, options::typeof(KA_OPTIONS))
    options == KA_OPTIONS || throw(CUDA.AOTCacheMiss(typeof(KA_DESC.f), KA_TT, options))
    return KA_IMAGE
end
