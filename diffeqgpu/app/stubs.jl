# Sealed CUDA-only application: this PoCL dependency chain is unused.
CUDACore.GPUCompiler.RUNTIME_CODEGEN && error("JLL stubs require runtime_codegen=false")
const JLL_STUBS = ("pocl_standalone_jll", "Hwloc_jll", "XML2_jll", "Libiconv_jll",)
for name in JLL_STUBS
    mod = only(mod for (id, mod) in Base.loaded_modules if id.name == name)
    @eval mod __init__() = nothing
end
