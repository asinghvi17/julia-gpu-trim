using Test, GPUCompiler
import GPUArrays, CUDACore
@assert GPUCompiler.RUNTIME_CODEGEN
@test typeof(GPUArrays.DataRef(identity, 1)) === GPUArrays.DataRef{Int,Any}
@test fieldtype(CUDACore.CuArray{Float32,1,CUDACore.DeviceMemory}, :data) ===
    GPUArrays.DataRef{CUDACore.Managed{CUDACore.DeviceMemory},Any}
using pocl_jll                 # register before any OpenCL API calls
using OpenCL
include("kernels.jl")

# Do not choose the default platform: a development host may also expose a GPU.
platform = only(filter(p -> occursin("portable computing language", lowercase(p.name)), OpenCL.cl.platforms()))
device = first(filter(d -> d.device_type == :cpu, OpenCL.cl.devices(platform)))
# OpenCL 1.0's setters query the previous default before changing it; initialize
# the task's explicit CPU selection so they cannot initialize another platform.
task_local_storage(:CLDevice, device)
OpenCL.cl.device!(device)
@test device.device_type == :cpu
@test CPU() isa KernelAbstractions.POCLBackend

function exercise(make_array, ::Type{T}) where T
    xhost = T.(mod.(0:512, 13))
    yhost = T.(mod.(0:512, 7))
    x, y = make_array(xhost), make_array(yhost)
    backend = get_backend(y)
    saxpy!(backend, 64)(y, T(2), x; ndrange=513)
    synchronize(backend)
    @test Array(y) == T(2) .* xhost .+ yhost
    # CLArray dispatches through GPUArrays' broadcast kernel. Array uses Base broadcast.
    z = T(3) .* x .+ y
    @test Array(z) == T(5) .* xhost .+ yhost

    input = make_array(xhost[1:512])
    sums = make_array(zeros(T, 8))
    reduce_groups!(backend, 64)(sums, input; ndrange=512)
    synchronize(backend)
    @test Array(sums) == vec(sum(reshape(xhost[1:512], 64, 8); dims=1))
    rev = make_array(zeros(T, 512))
    reverse_groups!(backend, 64)(rev, input; ndrange=512)
    synchronize(backend)
    @test Array(rev) == vec(reverse(reshape(xhost[1:512], 64, 8); dims=1))
end

@testset "KA POCL CPU Array: $T" for T in (Float32, Float64, Int)
    exercise(copy, T)
end
@testset "OpenCL POCL CLArray: $T" for T in (Float32, Float64, Int)
    exercise(CLArray, T)
end
