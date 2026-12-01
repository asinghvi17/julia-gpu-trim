# Exercise the actual native-wrapper macro in both JIT and sealed modes.
@eval OpenCL.cl begin
    const aot_test_calls = Ref(0)
    const aot_test_succeed_after = Ref(3)
    @checked function aot_test_retry(code::Int)
        aot_test_calls[] += 1
        return aot_test_calls[] >= aot_test_succeed_after[] ? CL_SUCCESS : code
    end
end
@testset "Native failures and bounded retries" begin
    OpenCL.cl.aot_test_calls[] = 0
    @test isnothing(OpenCL.cl.aot_test_retry(OpenCL.cl.CL_OUT_OF_RESOURCES))
    @test OpenCL.cl.aot_test_calls[] == 3
    OpenCL.cl.aot_test_calls[] = 0
    @test_throws OpenCL.cl.CLError OpenCL.cl.aot_test_retry(OpenCL.cl.CL_INVALID_VALUE)
    @test OpenCL.cl.aot_test_calls[] == 1
    OpenCL.cl.aot_test_calls[] = 0
    OpenCL.cl.aot_test_succeed_after[] = 4
    @test_throws OpenCL.cl.CLError OpenCL.cl.aot_test_retry(OpenCL.cl.CL_OUT_OF_HOST_MEMORY)
    @test OpenCL.cl.aot_test_calls[] == 3
    OpenCL.cl.aot_test_calls[] = 0
    @test OpenCL.cl.unchecked_aot_test_retry(OpenCL.cl.CL_OUT_OF_HOST_MEMORY) == OpenCL.cl.CL_OUT_OF_HOST_MEMORY
    @test OpenCL.cl.aot_test_calls[] == 1
end
