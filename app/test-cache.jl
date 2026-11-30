using CUDACore, GPUCompiler, Test
const CUDA = CUDACore
include("kernels.jl")
include("register-cache.jl")
@test !GPUCompiler.RUNTIME_CODEGEN
@test (@inferred CUDA.aot_image(typeof(vadd!), VADD_TT, (;))) === VADD_IMAGE
@test isempty(VADD_IMAGE.kernels)
@test VADD_IMAGE.image[1:4] == UInt8[0x7f,0x45,0x4c,0x46]
@test VADD_IMAGE.arch == v"8.6" # read from the cubin
@test_throws ErrorException CUDA.AOTImage(typeof(vadd!), VADD_TT, Vector{UInt8}(codeunits(".version 6.5")))
# a cubin of another kernel does not define this entry
@test_throws ErrorException CUDA.AOTImage(typeof(vadd!), VADD_TT, read(joinpath(@__DIR__, "ka-saxpy.cubin")))
# Unknown signature and unsupported options must fail before driver/context access.
for request in [() -> CUDA.cufunction(identity, Tuple{Float32}),
                () -> CUDA.cufunction(vadd!, VADD_TT; maxregs=8)]
    err = try
        request()
        nothing
    catch err
        err
    end
    @test err isa CUDA.AOTCacheMiss
    @test sprint(showerror, err) == "AOT kernel cache miss; runtime GPU compilation is disabled"
end
@test isempty(VADD_IMAGE.kernels)
println("AOT registry hit inference, ELF payload/entry/SM checks, signature miss and option miss passed without a GPU")
