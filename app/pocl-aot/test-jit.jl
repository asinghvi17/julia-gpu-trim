using Test, OpenCL, GPUCompiler, GPUArrays
include("../../ci/pocl/kernels.jl")
include("device.jl")
@assert GPUCompiler.RUNTIME_CODEGEN
backend = select_pocl_cpu()

@testset "Default JIT behavior on POCL: $T" for T in (Float32, Float64, Int32)
    xhost = T[mod(i, 13) for i in 1:513]
    yhost = T[mod(i, 7) for i in 1:513]
    x, y = CLArray(xhost), CLArray(yhost)
    @test typeof(y.data).parameters[2] === Any
    before = OpenCL.compilations[]
    saxpy!(backend, 64)(y, T(2), x; ndrange=513)
    synchronize(backend)
    @test Array(y) == T(2) .* xhost .+ yhost
    @test OpenCL.compilations[] > before
    cached = OpenCL.compilations[]
    saxpy!(backend, 64)(y, T(2), x; ndrange=513)
    synchronize(backend)
    @test OpenCL.compilations[] == cached
    @test Array(y) == T(4) .* xhost .+ yhost
    @test Array(T(3) .* x .+ y) == T(7) .* xhost .+ yhost
    input = CLArray(xhost[1:512])
    sums = CLArray(zeros(T, 8))
    reduce_groups!(backend, 64)(sums, input; ndrange=512)
    synchronize(backend)
    @test Array(sums) == vec(sum(reshape(xhost[1:512], 64, 8); dims=1))
    rev = CLArray(zeros(T, 512))
    reverse_groups!(backend, 64)(rev, input; ndrange=512)
    synchronize(backend)
    @test Array(rev) == vec(reverse(reshape(xhost[1:512], 64, 8); dims=1))
    foreach(OpenCL.unsafe_free!, (x, y, input, sums, rev))
end

include("test-retries.jl")
@testset "JIT diagnostics respect redirected stderr" begin
    mktemp() do path, io
        redirect_stderr(io) do
            wait(OpenCL.cl.log_error("redirected OpenCL diagnostic"))
        end
        flush(io)
        @test occursin("redirected OpenCL diagnostic", read(path, String))
    end
end
