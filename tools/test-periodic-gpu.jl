using Test, CUDACore, GPUCompiler
const CUDA = CUDACore
include("../app/register-resources.jl")
@test !GPUCompiler.RUNTIME_CODEGEN
x = CUDA.CuArray{Float32}(undef, 4099)
CUDA.synchronize()
# Finalization queues the real allocation; leave release to the periodic task.
finalize(x)
@test CUDA.aot_has_retired(CUDA.aot_retired_queues())
Base.sleep(2.2)
@test !CUDA.aot_has_retired(CUDA.aot_retired_queues())
println("periodic GPU resource cleanup PASS")
