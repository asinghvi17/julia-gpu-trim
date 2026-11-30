include("check-broadcast.jl")
@main(args::Vector{String})::Cint = check_broadcast()
