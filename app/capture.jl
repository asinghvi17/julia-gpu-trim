# Run in a normal, untrimmed Julia process, with runtime_codegen=true.
# Uses an explicit GPU target and never creates a CUDA device/context.
using CUDACore, GPUCompiler, LLVM
const CUDA = CUDACore
include("kernels.jl")
# the deployment target; `assemble.jl` assembles the PTX for the same SM
const TARGET = v"8.6"
const PTX = v"7.1"
T = CUDA.CuDeviceVector{Float32,CUDA.AS.Global}
tt = Tuple{T,T,T,Int}
source = GPUCompiler.methodinstance(typeof(vadd!), tt)
target = GPUCompiler.PTXCompilerTarget(cap=TARGET, ptx=PTX)
params = CUDA.CUDACompilerParams(sm=CUDA.SMVersion(TARGET), ptx=PTX)
# The vadd kernel uses no libdevice math. Exclude toolkit libraries so capture
# can run on a CPU-only host with no CUDA toolkit configured.
config = GPUCompiler.CompilerConfig(target, params; kernel=true, libraries=false)
job = GPUCompiler.CompilerJob(source, config)
ptx = CUDA.emit_ptx(job)
isempty(ptx.relocations.records) || error("AOT prototype requires relocation-free kernels")
write(joinpath(@__DIR__, "vadd.ptx"), ptx.asm)
open(joinpath(@__DIR__, "vadd-meta.toml"), "w") do io
    println(io, "entry = ", repr(ptx.entry))
    println(io, "arch = \"sm_", TARGET.major, TARGET.minor, "\"")
    println(io, "ptx = \"", PTX.major, ".", PTX.minor, "\"")
    println(io, "relocations = 0")
    println(io, "capture_julia = ", repr(string(VERSION)))
    println(io, "kernel_state_abi_bytes = ", Base.aligned_sizeof(CUDA.KernelState))
    println(io, "device_array_abi_bytes = ", Base.aligned_sizeof(T))
end
println("Captured ", ncodeunits(ptx.asm), " PTX bytes for ", tt)
