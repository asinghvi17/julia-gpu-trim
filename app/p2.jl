include("check-vadd.jl")
@main(args::Vector{String})::Cint = check_vadd()
