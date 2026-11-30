using CUDACore, GPUCompiler
const CUDA = CUDACore
include("kernels.jl")
include("register-cache.jl")
@assert !GPUCompiler.RUNTIME_CODEGEN
never_enrolled!(a) = nothing
@assert isempty(VADD_IMAGE.kernels)
err = try
    CUDA.@cuda threads=1 never_enrolled!(CUDA.CuDeviceVector{Float32,1}(reinterpret(Core.LLVMPtr{Float32,1}, C_NULL), (1,)))
    nothing
catch caught
    caught
end
@assert err isa CUDA.AOTCacheMiss
@assert err.f === typeof(never_enrolled!)
@assert isempty(VADD_IMAGE.kernels)
println("Unregistered @cuda kernel rejected before context or compilation")
