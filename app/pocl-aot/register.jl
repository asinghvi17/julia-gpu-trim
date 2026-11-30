using TOML, SHA
include("kernels.jl")
const FIXTURE_DIR = get(ENV, "POCL_AOT_FIXTURES", @__DIR__)
const META = TOML.parsefile(joinpath(FIXTURE_DIR, "saxpy.toml"))
const SPIRV = read(joinpath(FIXTURE_DIR, "saxpy.spv"))
@assert bytes2hex(sha256(SPIRV)) == META["sha256"]
@assert string(DESC.tt) == META["signature"]
@assert string(DESC.options) == META["options"]
const IMAGE = OpenCL.AOTImage(SPIRV, META["entry"]; extensions=META["extensions"])
function OpenCL.aot_image(::Type{typeof(DESC.f)}, ::Type{DESC.tt}, options::typeof(DESC.options))
    options == DESC.options || throw(OpenCL.AOTCacheMiss(typeof(DESC.f), DESC.tt, options))
    return IMAGE
end
