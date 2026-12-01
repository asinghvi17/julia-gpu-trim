# Keep callable namespaces identical during capture and sealed registration.
module NvidiaLane
using CUDACore, GPUArrays, KernelAbstractions
const CUDA = CUDACore
include("../kernels.jl")
include("../ka-kernels.jl")
include("../ka-signature.jl")
include("../broadcast-signature.jl")
const KA_SAXPY = ka_saxpy!(CUDABackend(), 256)

function signatures()
    A = null_device_vector(Float32, 1024)
    ka = CUDA.aot_signature(KA_SAXPY, (A, 2f0, A); ndrange=1024)
    bc = broadcast_aot_signature()
    return ((label="cuda-vadd", f=vadd!, tt=Tuple{typeof(A),typeof(A),typeof(A),Int}, options=(;)),
        (; label="cuda-ka", ka...), (; label="cuda-broadcast", bc...))
end

function check_kernels()
    for n in (1, 256, 513, 4099)
        x = Float32.(1:n) ./ 4f0
        y = Float32.(n:-1:1) ./ 2f0
        dx, dy, dz = CuArray(x), CuArray(y), CuArray{Float32}(undef, n)
        CUDA.@cuda threads=256 blocks=cld(n,256) vadd!(dz, dx, dy, n)
        Array(dz) == x + y || return false
        for a in (2f0, -1f0)
            copyto!(dy, y)
            KA_SAXPY(dy, a, dx; ndrange=n)
            Array(dy) == a .* x .+ y || return false
            copyto!(dy, y)
            dy .= a .* dx .+ dy
            Array(dy) == a .* x .+ y || return false
        end
        CUDA.unsafe_free!(dz)
        CUDA.unsafe_free!(dy)
        CUDA.unsafe_free!(dx)
    end
    return true
end

unregistered!(x) = nothing
function check_miss()
    try
        CUDA.cufunction(unregistered!, Tuple{Int})
    catch err
        return err isa CUDA.AOTCacheMiss
    end
    return false
end

@noinline function abandoned_allocation()
    CuArray(Float32[1,2,3,4])
    return
end
function check_lifecycle()
    before = CUDA.alloc_stats.free_count
    abandoned_allocation()
    GC.gc(true)
    Base.sleep(2.2) # exercise CUT's periodic retirement drainer
    CUDA.synchronize()
    CUDA.drain_retired()
    CUDA.release_held!(; reclaim=true)
    CUDA.alloc_stats.free_count > before || return false
    s = CUDA.CuStream()
    CUDA.stream!(s) do
        check_kernels() || error("NVIDIA temporary-stream kernels failed")
    end
    CUDA.synchronize(s)
    CUDA.unsafe_destroy!(s)
    GC.gc(true)
    CUDA.synchronize()
    return true
end

function check_errors()
    x = CuArray{Float32}(undef, 1)
    invalid = false
    try
        CUDA.@cuda threads=0 blocks=1 vadd!(x, x, x, 1)
    catch err
        invalid = err isa ErrorException && err.msg isa String &&
            occursin("Block dimensions", err.msg::String) && occursin("not positive", err.msg::String)
    end
    CUDA.unsafe_free!(x)
    return invalid
end
end

module AmdLane
include("../../amd/app/kernels.jl")
include("../../amd/app/signatures.jl")
@noinline function abandoned_allocation()
    ROCArray(Float32[1,2,3,4])
    return
end
function check_lifecycle()
    before = AMDGPU.alloc_stats.free_count
    abandoned_allocation()
    GC.gc(true)
    AMDGPU.synchronize()
    AMDGPU.alloc_stats.free_count > before || return false
    s = HIPStream()
    AMDGPU.stream!(s) do
        check_vadd() || error("AMD temporary-stream vadd failed")
    end
    GC.gc(true)
    GC.gc(true)
    AMDGPU.synchronize()
    return true
end
end
