# hipcompile already links the relocatable object in-process through LLVM 23.1.6.
# This stage checks the resulting hsaco registrations; no GPU/context is needed.
include("kernels.jl")
include("register.jl")
using SHA
open(joinpath(@__DIR__, "images", "SHA256SUMS"), "w") do io
    for path in sort(readdir(joinpath(@__DIR__, "images"); join=true))
        endswith(path, ".hsaco") || continue
        println(io, bytes2hex(sha256(read(path))), "  ", basename(path))
    end
end
println("All enrolled hsaco images validated")
