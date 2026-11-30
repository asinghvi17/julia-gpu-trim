# Run with runtime_codegen=true. No GPU arrays, context, or driver queries.
using CUDACore, GPUCompiler, LLVM, TOML
const CUDA = CUDACore
include("ka-kernels.jl")
include("ka-signature.jl")
obj = ka_saxpy!(CUDABackend(), 256)
A = null_device_vector(Float32, 1024)
desc = CUDA.aot_signature(obj, (A, 2.0f0, A); ndrange=1024)
println("callable = ", typeof(desc.f), "\ntt = ", desc.tt, "\noptions = ", desc.options)
target = GPUCompiler.PTXCompilerTarget(cap=v"8.6", ptx=v"7.1", maxthreads=256)
params = CUDA.CUDACompilerParams(sm=CUDA.SMVersion(v"8.6"), ptx=v"7.1")
config = GPUCompiler.CompilerConfig(target, params; kernel=true, libraries=false)
source = GPUCompiler.methodinstance(typeof(desc.f), desc.tt)
ptx = CUDA.emit_ptx(GPUCompiler.CompilerJob(source, config))
isempty(ptx.relocations.records) || error("AOT helper requires relocation-free kernels")
write(joinpath(@__DIR__, "ka-saxpy.ptx"), ptx.asm)
open(joinpath(@__DIR__, "ka-saxpy-meta.toml"), "w") do io
    TOML.print(io, Dict("entry"=>ptx.entry, "arch"=>"sm_86", "ptx"=>"7.1", "relocations"=>0,
        "capture_julia"=>string(VERSION), "signature"=>string(desc.tt), "options"=>string(desc.options)))
end
println("Captured ", ncodeunits(ptx.asm), " PTX bytes; relocations=0")
