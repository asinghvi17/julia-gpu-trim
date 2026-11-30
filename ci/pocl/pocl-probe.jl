# Deliberately no JLL stubs: this probe needs the real POCL initialization path.
include("kernels.jl")
function @main(args::Vector{String})::Cint
    x = Float32.(1:128)
    y = zeros(Float32, 128)
    backend = CPU()
    saxpy!(backend, 64)(y, 2.0f0, x; ndrange=128)
    synchronize(backend)
    return y == 2.0f0 .* x ? 0 : 1
end
