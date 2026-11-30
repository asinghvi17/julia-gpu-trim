include("check-vadd.jl")
include("register-cache.jl")
include("check-ka.jl")
include("check-broadcast.jl")
function @main(args::Vector{String})::Cint
    check_vadd() == 0 || return 1
    check_ka() == 0 || return 2
    check_broadcast() == 0 || return 3
    GC.gc(true)
    Base.sleep(2.2)
    CUDA.synchronize()
    return 0
end
