using CUDACore, GPUCompiler, KernelAbstractions, Test
const CUDA = CUDACore
include("ka-kernels.jl")
include("register-ka.jl")
@test !GPUCompiler.RUNTIME_CODEGEN
@test (@inferred CUDA.aot_image(typeof(KA_OBJ.f), KA_TT, KA_OPTIONS)) === KA_IMAGE
@test isempty(KA_IMAGE.kernels)
@test KA_IMAGE.image[1:4] == UInt8[0x7f,0x45,0x4c,0x46]
A = null_device_vector(Float32, 513)
desc = CUDA.aot_signature(KA_OBJ, (A, -1.0f0, A); ndrange=513)
@test desc.tt === KA_TT # lengths and scalar values are runtime arguments
@test desc.options == KA_OPTIONS
# options are matched in canonical order, and without the kernel name
@test CUDA.aot_options((; name=nothing, maxthreads=256, fastmath=false, always_inline=false)) === KA_OPTIONS
for options in (merge(KA_OPTIONS, (;maxthreads=128)), merge(KA_OPTIONS, (;fastmath=true)))
    err = try
        CUDA.aot_image(typeof(KA_OBJ.f), KA_TT, options)
        nothing
    catch caught
        caught
    end
    @test err isa CUDA.AOTCacheMiss
    @test sprint(showerror, err) == "AOT kernel cache miss; runtime GPU compilation is disabled"
end
other = CUDA.aot_signature(ka_saxpy!(CUDABackend(),128), (A, 2.0f0, A); ndrange=513)
@test other.tt !== KA_TT
@test_throws CUDA.AOTCacheMiss CUDA.aot_image(typeof(other.f), other.tt, other.options)
@test isempty(KA_IMAGE.kernels)
println("KA offline exact-signature inference, dynamic lengths/scalars, option/shape misses PASS")
