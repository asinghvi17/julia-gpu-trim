using CUDACore, GPUCompiler, LLVM, GPUArrays, KernelAbstractions, TOML
const CUDA = CUDACore
include("ka-signature.jl")
include("broadcast-signature.jl")
desc = broadcast_aot_signature()
println("callable = ", typeof(desc.f), "\ntt = ", desc.tt, "\noptions = ", desc.options)
target = GPUCompiler.PTXCompilerTarget(cap=v"8.6",ptx=v"7.1")
params = CUDA.CUDACompilerParams(sm=CUDA.SMVersion(v"8.6"),ptx=v"7.1")
config = GPUCompiler.CompilerConfig(target,params;kernel=true,libraries=false)
source = GPUCompiler.methodinstance(typeof(desc.f),desc.tt)
ptx = CUDA.emit_ptx(GPUCompiler.CompilerJob(source,config))
isempty(ptx.relocations.records) || error("AOT helper requires relocation-free kernels")
write(joinpath(@__DIR__,"broadcast.ptx"),ptx.asm)
open(joinpath(@__DIR__,"broadcast-meta.toml"),"w") do io
    TOML.print(io, Dict("entry"=>ptx.entry,"arch"=>"sm_86","ptx"=>"7.1","relocations"=>0,
        "capture_julia"=>string(VERSION),"signature"=>string(desc.tt),"options"=>string(desc.options)))
end
println("Captured ",ncodeunits(ptx.asm)," PTX bytes; relocations=0")
