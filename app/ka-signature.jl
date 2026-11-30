# Build-time only: null device-array descriptors contribute their types to
# `CUDA.aot_signature` and are never launched or dereferenced.
function null_device_vector(::Type{T}, n) where T
    CUDA.CuDeviceVector{T,CUDA.AS.Global}(
        reinterpret(Core.LLVMPtr{T,CUDA.AS.Global}, C_NULL), (n,))
end
