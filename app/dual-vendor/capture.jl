# Both targets are synthetic. Run with both vendors' devices hidden.
include("lanes.jl")
using GPUCompiler, TOML, SHA, CUDA_Compiler_jll
GPUCompiler.RUNTIME_CODEGEN || error("Capture requires the JIT environment")
out = joinpath(@__DIR__, "images")
mkpath(out)
for desc in NvidiaLane.signatures()
    C = NvidiaLane.CUDA
    target = PTXCompilerTarget(cap=v"8.6", ptx=v"7.1",
        maxthreads=desc.label == "cuda-ka" ? 256 : nothing)
    params = C.CUDACompilerParams(sm=C.SMVersion(v"8.6"), ptx=v"7.1")
    config = CompilerConfig(target, params; kernel=true, libraries=false)
    job = CompilerJob(methodinstance(typeof(desc.f), desc.tt), config)
    result = C.emit_ptx(job)
    isempty(result.relocations.records) || error("Host relocations are not enrolled")
    ptx = joinpath(out, desc.label * ".ptx")
    cubin = joinpath(out, desc.label * ".cubin")
    write(ptx, result.asm)
    run(`$(CUDA_Compiler_jll.ptxas()) --gpu-name sm_86 $ptx -o $cubin`)
    open(joinpath(out, desc.label * ".toml"), "w") do io
        TOML.print(io, Dict("entry"=>result.entry, "arch"=>"sm_86", "julia"=>string(VERSION),
            "signature"=>string(desc.tt), "options"=>string(desc.options), "relocations"=>0))
    end
    println("Captured ", desc.label, ": ", filesize(cubin), " bytes")
end
C = AmdLane.AMDGPU.Compiler
dev = AmdLane.AMDGPU.HIP.HIPDevice(Cint(0), Cint(1), "gfx1200", Cint(32), (1024,1024,1024), 1024)
for desc in AmdLane.signatures()
    config = C._compiler_config(dev; desc.options...)
    config.target.backend === :external || error("Expected external LLVM backend")
    result = C.hipcompile(CompilerJob(methodinstance(typeof(desc.f), desc.tt), config))
    isempty(result.global_hostcalls) || error("Hostcalls are not enrolled")
    isempty(result.relocations) || error("Host relocations are not enrolled")
    isempty(result.exception_sites) || error("Exception sites need explicit enrollment")
    label = "amd-" * desc.label
    write(joinpath(out, label * ".hsaco"), result.obj)
    open(joinpath(out, label * ".toml"), "w") do io
        TOML.print(io, Dict("entry"=>result.entry, "arch"=>"gfx1200", "julia"=>string(VERSION),
            "llvm"=>string(C.external_llvm_version()), "signature"=>string(desc.tt),
            "options"=>string(desc.options), "relocations"=>0, "hostcalls"=>0, "exception_sites"=>0))
    end
    println("Captured ", label, ": ", length(result.obj), " bytes")
end
open(joinpath(out, "SHA256SUMS"), "w") do io
    for name in sort(readdir(out))
        endswith(name, ".cubin") || endswith(name, ".hsaco") || continue
        println(io, bytes2hex(sha256(read(joinpath(out, name)))), "  ", name)
    end
end
NvidiaLane.CUDA.task_local_state() === nothing || error("Capture created CUDA task state")
println("CUDA task state: none")
isempty(AmdLane.AMDGPU.HIP.CONTEXTS.payload) || error("Capture created a HIP context")
println("HIP contexts: 0; offline capture complete")
