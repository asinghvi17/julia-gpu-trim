# Run with CUDA_VISIBLE_DEVICES=-1; compilation must not need a GPU context.
include("sweep.jl")
using .LVSweep, CUDACore, KernelAbstractions, SciMLBase, StaticArrays, DiffEqGPU
const CUDA = CUDACore
const CC = CUDACore
const GCmp = CC.GPUCompiler
const KA = KernelAbstractions
const BACKEND = CUDABackend(; prefer_blocks=true)
# These must remain const global kernel objects for later typed-cache enrollment.
const ADAPTIVE_KERNEL = DiffEqGPU.ode_asolve_kernel(BACKEND)
const FIXED_KERNEL = DiffEqGPU.ode_solve_kernel(BACKEND)
const FILL_KERNEL = DiffEqGPU._fill_time_kernel!(CUDABackend())
function descriptor(::Type{T}, dims::NTuple{N,Int}) where {T,N}
    ptr = reinterpret(Core.LLVMPtr{T,CC.AS.Global}, C_NULL)
    return CuDeviceArray{T,N,CC.AS.Global}(ptr, dims)
end
function signatures()
    @assert SciMLBase.specialization(LVSweep.problem().prob.f) === SciMLBase.FullSpecialize
    prob = DiffEqGPU._adapt_kernel_problem(BACKEND,
        DiffEqGPU.make_prob_compatible(LVSweep.problem().prob))
    probs = descriptor(typeof(prob), (LVSweep.TRAJECTORIES,))
    us = descriptor(typeof(LVSweep.U0), (2,LVSweep.TRAJECTORIES))
    ts = descriptor(Float32, (2,LVSweep.TRAJECTORIES))
    callback = SciMLBase.CallbackSet()
    common = (probs, GPUTsit5(), us, ts, 0.01f0, callback, nothing)
    return (("adaptive", ADAPTIVE_KERNEL, (common..., 1.0f-6, 1.0f-5, nothing, Val(false)), LVSweep.TRAJECTORIES),
        ("fixed", FIXED_KERNEL, (common..., nothing, Val(false)), LVSweep.TRAJECTORIES),
        ("fill", FILL_KERNEL, (ts, 0.0f0), 2 * LVSweep.TRAJECTORIES))
end
