using CUDACore, GPUCompiler
const CUDA = CUDACore
include("kernels.jl")
include("register-cache.jl")
@assert !GPUCompiler.RUNTIME_CODEGEN
@assert isempty(VADD_IMAGE.kernels)
for d in 0:1
    CUDA.device!(d)
    for n in (1, 256, 513, 4099)
        host_a = Float32.(1:n)
        host_b = Float32.(n:-1:1)
        a = CuArray(host_a)
        b = CuArray{Float32}(undef,n)
        copyto!(b, CuArray(host_b)) # dense D2D copy
        c = CuArray{Float32}(undef,n)
        CUDA.@cuda threads=256 blocks=cld(n,256) vadd!(c,a,b,n)
        CUDA.synchronize()
        @assert Array(c) == host_a + host_b
    end
    println("device ", d, ": H2D/D2D/D2H and sealed @cuda numerics PASS")
end
@assert length(VADD_IMAGE.kernels) == 2
println("one runtime module/function/state per context; repeat launches reuse handles")
