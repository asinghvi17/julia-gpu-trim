const opaque = Ref{Any}(identity)
function @main(args::Vector{String})::Cint
    return opaque[](0)
end
