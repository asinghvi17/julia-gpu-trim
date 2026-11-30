include("kernels.jl")
include("register.jl")
include("stubs.jl")

@noinline function abandoned_allocation()
    ROCArray(Float32[1,2,3,4])
    return
end

@noinline function use_temporary_stream()
    s = HIPStream()
    AMDGPU.stream!(s) do
        check_vadd() || error("Temporary-stream vadd failed")
    end
    return
end

function @main(args::Vector{String})::Cint
    before = AMDGPU.alloc_stats.free_count
    abandoned_allocation()
    GC.gc(true)
    AMDGPU.synchronize()
    AMDGPU.alloc_stats.free_count > before || return 1
    use_temporary_stream()
    GC.gc(true)
    GC.gc(true)
    AMDGPU.synchronize()
    return 0
end
