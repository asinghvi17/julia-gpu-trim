using CUDACore, GPUCompiler, KernelAbstractions
const CUDA = CUDACore
include("ka-kernels.jl")
include("register-ka.jl")
@assert !GPUCompiler.RUNTIME_CODEGEN
@assert isempty(KA_IMAGE.kernels)
for d in 0:1
    CUDA.device!(d)
    for n in (1,256,513,4099), a in (2.0f0,-1.0f0)
        host_x = Float32.(1:n) ./ 4.0f0
        host_y = Float32.(n:-1:1) ./ 2.0f0
        x, y = CuArray(host_x), CuArray(host_y)
        ka_saxpy!(CUDABackend(), 256)(y, a, x; ndrange=n)
        KernelAbstractions.synchronize(CUDABackend())
        @assert Array(y) == a .* host_x .+ host_y
    end
    println("device ",d,": sealed KA saxpy, varied scalars/lengths and partial workgroups PASS")
end
@assert length(KA_IMAGE.kernels) == 2
println("KA context handles are reused; both device contexts loaded their own cubin")
