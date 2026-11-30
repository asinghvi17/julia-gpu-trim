using GPUCompiler, TOML, SHA
include("kernels.jl")
include("device.jl")
include("metadata.jl")
@assert GPUCompiler.RUNTIME_CODEGEN
backend = select_pocl_cpu()
config = OpenCL.compiler_config(OpenCL.cl.device(); DESC.options...)
job = GPUCompiler.CompilerJob(GPUCompiler.methodinstance(typeof(DESC.f), DESC.tt), config)
compiled = OpenCL.compile_to_obj(job)
compiled.device_rng && error("Phase 1 does not enroll RNG kernels")
# Validate before saving; also revalidated when enrolled in the host image.
profile = OpenCL.aot_device_profile(config)
versions = compiler_versions()
image = OpenCL.AOTImage(compiled.obj, compiled.entry; profile, versions,
                        device_rng=compiled.device_rng)
OpenCL.aot_check_device(image, OpenCL.cl.device())
out = isempty(ARGS) ? (@__DIR__) : abspath(ARGS[1])
mkpath(out)
write(joinpath(out, "saxpy.spv"), compiled.obj)
open(joinpath(out, "saxpy.toml"), "w") do io
    TOML.print(io, Dict("entry" => compiled.entry, "sha256" => bytes2hex(sha256(compiled.obj)),
        "julia" => string(VERSION), "versions" => versions, "spirv" => string(image.spirv_version),
        "signature" => string(DESC.tt), "options" => string(DESC.options),
        "profile" => profile_metadata(profile), "device_rng" => compiled.device_rng,
        "device" => OpenCL.cl.device().name); sorted=true)
end
println("Captured ", length(compiled.obj), " SPIR-V bytes: ", compiled.entry)
