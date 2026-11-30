include("lanes.jl")
include("register.jl")
include("selection.jl")
using AMDGPU
include("../../amd/app/stubs.jl")

function @main(args::Vector{String})::Cint
    # Direct calls keep both branches concrete for the safe-trim verifier.
    NvidiaLane.check_miss() || return 10
    amd_miss = false
    try
        AmdLane.AMDGPU.hipfunction(AmdLane.unregistered!, Tuple{Int})
    catch err
        amd_miss = err isa AmdLane.AMDGPU.Compiler.AOTCacheMiss
    end
    amd_miss || return 11
    if nvidia_usable()
        Core.println("backend: NVIDIA sm_86")
        NvidiaLane.check_kernels() || return 1
        NvidiaLane.check_errors() || return 8
        NvidiaLane.check_lifecycle() || return 2
        Core.println("NVIDIA: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS")
    else
        Core.println("no compatible NVIDIA device (requires major 8, capability >= 8.6)")
        if amd_usable()
            Core.println("backend: AMD gfx1200")
            AmdLane.check_vadd() || return 3
            AmdLane.check_ka() || return 4
            AmdLane.check_broadcast() || return 5
            AmdLane.check_errors() || return 6
            AmdLane.check_lifecycle() || return 7
            Core.println("AMD: vadd, KA saxpy, broadcast, cache miss, lifecycle PASS")
        else
            Core.println("no compatible AMD device (requires gfx1200)")
        end
    end
    return 0
end
