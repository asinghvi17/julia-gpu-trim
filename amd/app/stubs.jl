AMDGPU.GPUCompiler.RUNTIME_CODEGEN && error("Stubs require runtime_codegen=false")
# No runtime device compiler, OpenCL, or vendor-library discovery in this application.
const STUBS = ("pocl_standalone_jll", "Hwloc_jll", "XML2_jll", "Libiconv_jll",
    "AMDGPU_LLVM_Backend_jll", "LLVMDowngrader_jll", "ROCm_Runtime", "ROCm_Runtime_Discovery",
    "LLVMExtra_jll", "SLEEF_jll", "SPIRV_LLVM_Backend_jll", "SPIRV_Tools_jll",
    "LLVMOpenMP_jll", "LibTracyClient_jll", "Xorg_libpciaccess_jll",
    "tree_sitter_gcn_jll", "tree_sitter_llvm_jll", "tree_sitter_ptx_jll", "tree_sitter_spirv_jll",
    "LLVM")
for name in STUBS
    modules = [mod for (id,mod) in Base.loaded_modules if id.name == name]
    isempty(modules) && continue
    mod = only(modules)
    @eval mod __init__() = nothing
end
