using CUDACore, GPUCompiler, KernelAbstractions
const CUDA = CUDACore
include("kernels.jl")
include("ka-kernels.jl")
@assert GPUCompiler.RUNTIME_CODEGEN
n=513
x=CuArray(fill(1.25f0,n)); y=CuArray(fill(0.5f0,n)); z=CuArray{Float32}(undef,n)
CUDA.@cuda threads=256 blocks=cld(n,256) vadd!(z,x,y,n)
CUDA.synchronize()
@assert all(==(1.75f0),Array(z))
ka_saxpy!(CUDABackend(),256)(y,2.0f0,x;ndrange=n)
KernelAbstractions.synchronize(CUDABackend())
@assert all(==(3.0f0),Array(y))
y .= 2.0f0 .* x .+ y
CUDA.synchronize()
@assert all(==(5.5f0),Array(y))
println("runtime_codegen=true: ordinary @cuda, KA and broadcast compile/launch PASS without registrations")
