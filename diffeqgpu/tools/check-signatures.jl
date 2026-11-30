include("../app/register.jl")
import LinearAlgebra
const StaticArraysCore = StaticArrays.StaticArraysCore
function read_signatures(path)
    Dict(m.captures[1] => Core.eval(Main, Meta.parse(m.captures[2])) for m in
        eachmatch(r"^F = (.*)\nTT = (.*)$"m, read(path, String)))
end
runtime = read_signatures(joinpath(@__DIR__, "../reference/phase1-kernel-requests.txt"))
offline = read_signatures(joinpath(@__DIR__, "../app/capture/signatures.txt"))
@assert length(runtime) == length(offline) == 3
for desc in LV_SIGNATURES
    f = string(typeof(desc.kernel.f))
    @assert runtime[f] === offline[f] === desc.tt
    @assert desc.options == (always_inline=false, fastmath=false)
    println(f, ": phase 1 TT === recaptured TT === enrolled TT; options match")
end
@assert !CC._initialized[]
println("All three signatures match without initializing CUDA")
