using Test, CUDACore
const CUDA = CUDACore
include("../app/kernels.jl")
include("../app/register-cache.jl")

@testset "sealed diagnostic behavior" begin
    err = try
        CUDA.alignment_error(Float32, CUDA.CuPtr{Float32}(3), 4)
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("address 3", err.msg)
    @test occursin("4-byte alignment", err.msg)
    @test occursin("copy", err.msg)

    miss = try
        CUDA.cufunction(identity, Tuple{Nothing})
    catch e
        e
    end
    @test miss isa CUDA.AOTCacheMiss
    @test miss.f === typeof(identity) && miss.tt === Tuple{Nothing}
    @test occursin("AOT kernel cache miss", sprint(showerror, miss))

    a = CUDA.CuArray{Float32}(undef, 1)
    launch_error = try
        CUDA.@cuda threads=0 blocks=1 vadd!(a, a, a, 1)
    catch e
        e
    end
    @test launch_error isa CUDA.CuError
    @test launch_error.code == CUDA.ERROR_INVALID_VALUE
    message = sprint(showerror, launch_error)
    @test occursin("CUDA error", message)
    @test occursin("INVALID_VALUE", message)
end
println("driver=", CUDA.driver_version(), " runtime=", CUDA.runtime_version(),
        " capability=", CUDA.capability(CUDA.device()),
        " runtime_codegen=", CUDA.GPUCompiler.RUNTIME_CODEGEN)
