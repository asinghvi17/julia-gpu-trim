using CUDACore, KernelAbstractions
const CUDA = CUDACore
include("ka-kernels.jl")
include("register-ka.jl")
function check_ka()::Cint
    for n in (1, 256, 513, 4099), a in (2.0f0, -1.0f0)
        host_x = Float32.(1:n) ./ 4.0f0
        host_y = Float32.(n:-1:1) ./ 2.0f0
        x, y = CuArray(host_x), CuArray(host_y)
        KA_OBJ(y, a, x; ndrange=n)
        KernelAbstractions.synchronize(CUDABackend())
        Array(y) == a .* host_x .+ host_y || return 1
    end
    return 0
end
