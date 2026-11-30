using Test, GPUCompiler
include("register.jl")
@assert !GPUCompiler.RUNTIME_CODEGEN

@testset "SPIR-V enrollment and exact lookup" begin
    @test OpenCL.aot_options((; name=nothing, always_inline=true)) ===
          OpenCL.aot_options((; always_inline=true, name=nothing))
    @test OpenCL.aot_image(typeof(DESC.f), DESC.tt, DESC.options) === IMAGE
    before = OpenCL.compilations[]
    @test_throws OpenCL.AOTCacheMiss OpenCL.clfunction(identity, DESC.tt; DESC.options...)
    @test_throws OpenCL.AOTCacheMiss OpenCL.clfunction(DESC.f, Tuple{}; DESC.options...)
    @test_throws OpenCL.AOTCacheMiss OpenCL.clfunction(DESC.f, DESC.tt; name="wrong")
    @test_throws OpenCL.AOTCacheMiss OpenCL.clfunction(DESC.f, DESC.tt; name=nothing, debug_level=0)
    @test OpenCL.compilations[] == before
    @test isempty(IMAGE.handles())
    @test !OpenCL.cl.initialized[]
    @test_throws ArgumentError OpenCL.AOTImage(UInt8[], IMAGE.entry)
    @test_throws ArgumentError OpenCL.AOTImage(SPIRV, "nonexistent_entry")
    truncated = SPIRV[1:end-1]
    @test_throws ArgumentError OpenCL.AOTImage(truncated, IMAGE.entry)
    corrupt = copy(SPIRV)
    corrupt[1] = 0x00
    @test_throws ArgumentError OpenCL.AOTImage(corrupt, IMAGE.entry)
end
