include("kernels.jl")
function @main(args::Vector{String})::Cint
    return check_ka() ? 0 : 1
end
