using Test, GPUCompiler
include("register.jl")
include("device.jl")
@assert !GPUCompiler.RUNTIME_CODEGEN

@testset "Native handles are bound to runtime contexts" begin
    select_pocl_cpu()
    dev = OpenCL.cl.device()
    available = OpenCL.device_features(dev)
    # Select a real registered feature absent on this POCL device.
    missing = first(f for f in OpenCL.FEATURES
                    if available & OpenCL.feature_bit(f.name) == 0)
    incompatible = OpenCL.AOTImage(SPIRV, IMAGE.entry;
        profile=OpenCL.AOTDeviceProfile(; features=OpenCL.feature_bit(missing.name)))
    @test_throws OpenCL.AOTCapabilityError OpenCL.aot_check_device(incompatible, dev)
    @test isempty(incompatible.handles())
    @test OpenCL.compilations[] == 0
    ctx1 = OpenCL.cl.context()
    k1 = OpenCL.clfunction(DESC.f, DESC.tt; DESC.options...)
    @test OpenCL.clfunction(DESC.f, DESC.tt; DESC.options...).fun === k1.fun
    @test length(IMAGE.handles()) == 1
    ctx2 = OpenCL.cl.Context(OpenCL.cl.device())
    OpenCL.cl.context!(ctx2)
    try
        k2 = OpenCL.clfunction(DESC.f, DESC.tt; DESC.options...)
        @test k2.fun !== k1.fun
        @test OpenCL.OpenCLKernels.kernel_context(k2.fun) == ctx2.id
        @test length(IMAGE.handles()) == 2
    finally
        OpenCL.cl.context!(ctx1)
    end
    @test OpenCL.clfunction(DESC.f, DESC.tt; DESC.options...).fun === k1.fun
    @test OpenCL.compilations[] == 0
    OpenCL.program_backend!(:opencl)
    try
        @test_throws ArgumentError OpenCL.clfunction(DESC.f, DESC.tt; DESC.options...)
    finally
        OpenCL.program_backend!(:spirv)
    end
end

# Exercise the actual macro used to generate sealed native wrappers, including
# both bounded OOM retries and non-retryable error propagation.
@eval OpenCL.cl begin
    const aot_test_calls = Ref(0)
    @checked function aot_test_retry(code)
        aot_test_calls[] += 1
        aot_test_calls[] < 3 ? code : CL_SUCCESS
    end
end
@testset "Native failures and bounded retries" begin
    OpenCL.cl.aot_test_calls[] = 0
    OpenCL.cl.aot_test_retry(OpenCL.cl.CL_OUT_OF_RESOURCES)
    @test OpenCL.cl.aot_test_calls[] == 3
    OpenCL.cl.aot_test_calls[] = 0
    @test_throws OpenCL.cl.CLError OpenCL.cl.aot_test_retry(OpenCL.cl.CL_INVALID_VALUE)
    @test OpenCL.cl.aot_test_calls[] == 1
    program = OpenCL.cl.Program(; source="__kernel void invalid(")
    err = try
        OpenCL.aot_build_program(program, OpenCL.cl.device())
        nothing
    catch e
        e
    end
    @test err isa ErrorException
    @test occursin("OpenCL AOT program build failed", err.msg)
    @test occursin("error", lowercase(err.msg))
end
