module LVSweep
using DiffEqGPU, SciMLBase, StaticArrays, CUDACore, KernelAbstractions
const CUDA = CUDACore
const TRAJECTORIES = 4096 # 8^4 grid
const TSPAN = (0.0f0, 5.0f0)
const U0 = SVector(1.0f0, 1.0f0)
@inline function lotka(u, p, t)
    α, β, γ, δ = p
    x, y = u
    return SVector(α*x - β*x*y, δ*x*y - γ*y)
end
@inline function parameters(i)
    j = i - 1
    return SVector(1.2f0 + 0.05f0 * (j % 8),
        0.8f0 + 0.04f0 * ((j ÷ 8) % 8),
        2.5f0 + 0.08f0 * ((j ÷ 64) % 8),
        0.8f0 + 0.04f0 * ((j ÷ 512) % 8))
end
struct GridProblem end
(::GridProblem)(prob::P, ctx::C) where {P,C} = remake(prob; p=parameters(ctx.sim_id))
function problem()
    prob = ODEProblem{false, SciMLBase.FullSpecialize}(lotka, U0, TSPAN, parameters(1))
    return EnsembleProblem(prob; prob_func=GridProblem(),
        output_func=SciMLBase.DEFAULT_OUTPUT_FUNC, reduction=SciMLBase.DEFAULT_REDUCTION,
        safetycopy=false)
end
function sweep(; adaptive=true)
    return solve(problem(), GPUTsit5(), EnsembleGPUKernel(CUDABackend(), 0.0);
        trajectories=TRAJECTORIES, adaptive, dt=0.01f0,
        abstol=1.0f-6, reltol=1.0f-5, save_everystep=false)
end
function write_csv(io, sol)
    println(io, "trajectory,alpha,beta,gamma,delta,prey,predator")
    for i in 1:TRAJECTORIES
        p = parameters(i)
        u = sol.u[i].u[end]
        print(io, i, ',')
        for value in p
            print(io, value, ',')
        end
        println(io, u[1], ',', u[2])
    end
end
function main(args::Vector{String})::Cint
    CUDA.device!(isempty(args) ? 0 : parse(Int, args[1]))
    mode = length(args) >= 3 ? args[3] : "adaptive"
    mode in ("adaptive", "fixed") || throw(ArgumentError("mode must be adaptive or fixed"))
    sol = sweep(; adaptive=mode == "adaptive")
    CUDA.synchronize()
    outfile = length(args) >= 2 ? args[2] : "lv.csv"
    open(io -> write_csv(io, sol), outfile, "w")
    return 0
end
end
