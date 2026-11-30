include("kernels.jl")
function @main(args::Vector{String})::Cint
    return check_errors() ? 0 : 1
end
