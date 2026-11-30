include("lanes.jl")
using Test, GPUCompiler
@test !GPUCompiler.RUNTIME_CODEGEN
@test NvidiaLane.CUDA.task_local_state() === nothing
@test isempty(AmdLane.AMDGPU.HIP.CONTEXTS.payload)
include("register.jl")
@test NvidiaLane.check_miss()
@test_throws AmdLane.AMDGPU.Compiler.AOTCacheMiss AmdLane.AMDGPU.hipfunction(AmdLane.unregistered!, Tuple{Int})
for desc in NvidiaLane.signatures()
    C = NvidiaLane.CUDA
    @test C.aot_image(typeof(desc.f), desc.tt, C.aot_options(desc.options)) isa C.AOTImage
    @test_throws C.AOTCacheMiss C.aot_image(typeof(desc.f), desc.tt, (; unexpected=true))
end
for desc in AmdLane.signatures()
    C = AmdLane.AMDGPU.Compiler
    @test C.aot_image(typeof(desc.f), desc.tt, C.aot_options(desc.options)) isa C.AOTImage
    @test_throws C.AOTCacheMiss C.aot_image(typeof(desc.f), desc.tt, (; unexpected=true))
end
@test NvidiaLane.CUDA.task_local_state() === nothing
@test isempty(AmdLane.AMDGPU.HIP.CONTEXTS.payload)
println("12 images registered; both typed cache misses PASS; no GPU contexts created")
