include("kernels.jl")
function @main(args::Vector{String})::Cint
    check_vadd() || return 1
    check_ka() || return 2
    check_broadcast() || return 3
    GC.gc(true)
    AMDGPU.synchronize()
    return 0
end
