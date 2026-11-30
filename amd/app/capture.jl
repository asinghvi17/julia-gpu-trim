# Run in the JIT environment with HIP_VISIBLE_DEVICES=-1 and ROCR_VISIBLE_DEVICES=-1.
# Uses a synthetic target descriptor; no GPU, context or device allocation is queried.
include("kernels.jl")
include("signatures.jl")
using GPUCompiler
using TOML
GPUCompiler.RUNTIME_CODEGEN || error("Capture requires runtime_codegen=true")
C = AMDGPU.Compiler
target_device = AMDGPU.HIP.HIPDevice(Cint(0), Cint(1), "gfx1200", Cint(32), (1024,1024,1024), 1024)
capture_dir = joinpath(@__DIR__, "images")
mkpath(capture_dir)
for desc in signatures()
    config = C._compiler_config(target_device; desc.options...)
    config.target.backend === :external || error("Capture requires the external LLVM backend")
    job = CompilerJob(methodinstance(typeof(desc.f), desc.tt), config)
    result = C.hipcompile(job)
    isempty(result.global_hostcalls) || error("Hostcalls need explicit sealed support")
    isempty(result.relocations) || error("Host relocations need explicit sealed support")
    isempty(result.exception_sites) || error("Nonempty exception sites require explicit enrollment")
    write(joinpath(capture_dir, desc.label*".hsaco"), result.obj)
    open(joinpath(capture_dir,desc.label*".toml"), "w") do io
        TOML.print(io, Dict("entry"=>result.entry, "arch"=>"gfx1200",
            "julia"=>string(VERSION), "llvm"=>string(C.external_llvm_version()),
            "signature"=>string(desc.tt), "options"=>string(desc.options),
            "relocations"=>0, "hostcalls"=>0,
            "exception_sites"=>length(result.exception_sites)))
    end
    println("Captured ", desc.label, ": ", length(result.obj), " bytes, ",
            length(result.exception_sites), " exception sites")
end
