using GPUCompiler, TOML, SHA
include("kernels.jl")
include("device.jl")
@assert GPUCompiler.RUNTIME_CODEGEN
backend = select_pocl_cpu()
config = OpenCL.compiler_config(OpenCL.cl.device(); DESC.options...)
job = GPUCompiler.CompilerJob(GPUCompiler.methodinstance(typeof(DESC.f), DESC.tt), config)
compiled = OpenCL.compile_to_obj(job)
compiled.device_rng && error("Phase 1 does not enroll RNG kernels")
# Validate before saving; also revalidated when enrolled in the host image.
OpenCL.AOTImage(compiled.obj, compiled.entry)
out = isempty(ARGS) ? (@__DIR__) : abspath(ARGS[1])
mkpath(out)
write(joinpath(out, "saxpy.spv"), compiled.obj)
extensions = ["cl_khr_fp64"] # conservative match for the captured compiler profile
open(joinpath(out, "saxpy.toml"), "w") do io
    TOML.print(io, Dict("entry" => compiled.entry, "sha256" => bytes2hex(sha256(compiled.obj)),
        "julia" => string(VERSION), "opencl" => "1.0.0", "spirv" => "1.4",
        "signature" => string(DESC.tt), "options" => string(DESC.options),
        "extensions" => extensions, "device" => OpenCL.cl.device().name))
end
println("Captured ", length(compiled.obj), " SPIR-V bytes: ", compiled.entry)
