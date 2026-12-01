using TOML, SHA
include("kernels.jl")
include("metadata.jl")
const FIXTURE_DIR = get(ENV, "POCL_AOT_FIXTURES", @__DIR__)
const META = TOML.parsefile(joinpath(FIXTURE_DIR, "saxpy.toml"))
# Fail before enrollment when a fixture was captured with a different compiler
# or feature-bit layout. Regenerate with capture.jl after upgrading packages.
@assert META["julia"] == string(VERSION) "Stale AOT fixture: Julia version changed (captured $(META["julia"]), running $VERSION); rerun capture.jl"
@assert META["versions"] == compiler_versions() "Stale AOT fixture: package versions changed; rerun capture.jl"
const SPIRV = read(joinpath(FIXTURE_DIR, "saxpy.spv"))
@assert bytes2hex(sha256(SPIRV)) == META["sha256"]
@assert string(DESC.tt) == META["signature"]
@assert string(DESC.options) == META["options"]
const IMAGE = OpenCL.AOTImage(SPIRV, META["entry"]; profile=captured_profile(META["profile"]),
    versions=Dict{String,String}(META["versions"]), device_rng=META["device_rng"])
@assert string(IMAGE.spirv_version) == META["spirv"]
function OpenCL.aot_image(::Type{typeof(DESC.f)}, ::Type{DESC.tt}, options::typeof(DESC.options))
    options == DESC.options || throw(OpenCL.AOTCacheMiss(typeof(DESC.f), DESC.tt, options))
    return IMAGE
end
