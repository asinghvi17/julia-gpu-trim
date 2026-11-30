# Ordinary CUDA APIs. The exact kernel is enrolled before image generation.
using CUDACore
const CUDA = CUDACore
include("kernels.jl")
function check_vadd()::Cint
    for n in (1, 256, 513, 4099)
        host_a = Float32.(1:n) ./ 4.0f0
        host_b = Float32.(n:-1:1) ./ 2.0f0
        a = CUDA.CuArray(host_a)
        b = CUDA.CuArray{Float32}(undef, n)
        copyto!(b, CUDA.CuArray(host_b))
        c = CUDA.CuArray{Float32}(undef, n)
        CUDA.@cuda threads=256 blocks=cld(n,256) vadd!(c, a, b, n)
        CUDA.synchronize()
        Array(c) == host_a + host_b || return 1
    end
    return 0
end
