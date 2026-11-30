function @main(args::Vector{String})::Cint
    xs = Any[1, "a", 2.5]
    println(xs[length(args) % 3 + 1])
    return 0
end
