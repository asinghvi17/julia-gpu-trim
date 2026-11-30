include("kernels.jl")
function @main(args::Vector{String})::Cint
    return check_broadcast() ? 0 : 1
end
