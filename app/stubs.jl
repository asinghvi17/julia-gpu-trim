# Sealed CUDA-only application: the PoCL chain, LLVM extensions and compiler cache
# are build-only. These modules resolve artifacts in __init__ even with lazy dlopen.
CUDACore.GPUCompiler.RUNTIME_CODEGEN && error("JLL stubs require runtime_codegen=false")
const JLL_STUBS = ("pocl_standalone_jll", "Hwloc_jll", "XML2_jll", "Libiconv_jll",
                   "LLVMExtra_jll", "LMDB_jll", "SLEEF_jll", "SPIRV_LLVM_Backend_jll",
                   "SPIRV_Tools_jll", "Xorg_libpciaccess_jll")
for name in JLL_STUBS
    mod = only(mod for (id, mod) in Base.loaded_modules if id.name == name)
    @eval mod __init__() = nothing
end
# LLVM is build-only too. Non-bundled executables can still see Julia's libLLVM,
# so its initializer would request LLVMExtra after we disabled the JLL initializer.
# Keep generated-function library setup intact for compilation of the image.
@eval CUDACore.GPUCompiler.LLVM __init__() = nothing
