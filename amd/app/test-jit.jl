include("kernels.jl")
@assert AMDGPU.GPUCompiler.RUNTIME_CODEGEN
expected = AMDGPU.GPUArrays.DataRef{AMDGPU.Managed{AMDGPU.Mem.HIPBuffer},Any}
@assert fieldtype(ROCArray{Float32,1,AMDGPU.Mem.HIPBuffer}, :buf) === expected
@assert check_vadd()
@assert check_ka()
@assert check_broadcast()
@assert check_errors()
GC.gc(true)
AMDGPU.synchronize()
println("JIT layout and all numerical/error probes passed; HIP ", AMDGPU.HIP.runtime_version())
