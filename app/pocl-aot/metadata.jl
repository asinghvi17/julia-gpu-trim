# Evaluated only during capture/registration, never by the sealed launch path.
using Pkg
function compiler_versions()
    names = ("OpenCL", "GPUCompiler", "KernelAbstractions", "KernelInterface",
             "LLVM", "SPIRVIntrinsics", "SPIRV_LLVM_Backend_jll", "SPIRV_Tools_jll",
             "GPUArrays", "GPUToolbox")
    Dict(d.name => string(d.version) for d in values(Pkg.dependencies()) if d.name in names)
end
function profile_metadata(profile)
    Dict("features" => string(profile.features),
         "supports_fp16" => profile.supports_fp16, "supports_fp64" => profile.supports_fp64,
         "atomics" => Dict(string(f) => getfield(profile.atomics, f)
                           for f in fieldnames(OpenCL.SPIRVAtomics)),
         "sub_group_size" => something(profile.sub_group_size, 0),
         "driver" => string(profile.driver))
end
function captured_profile(meta)
    atomics = OpenCL.SPIRVAtomics(; (f => meta["atomics"][string(f)]
                                   for f in fieldnames(OpenCL.SPIRVAtomics))...)
    OpenCL.AOTDeviceProfile(; features=parse(UInt64, meta["features"]),
        supports_fp16=meta["supports_fp16"], supports_fp64=meta["supports_fp64"], atomics,
        sub_group_size=meta["sub_group_size"] == 0 ? nothing : meta["sub_group_size"],
        driver=Symbol(meta["driver"]))
end
