include("kernels.jl")
function @main(args::Vector{String})::Cint
    return check_vadd() ? 0 : 1
end
