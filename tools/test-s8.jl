# Run in the sealed environment after tools/setup.jl <root> --s8.
using CUDACore, GPUCompiler, JuliaC

@assert !GPUCompiler.RUNTIME_CODEGEN
@assert CUDACore.local_toolkit === false
@assert CUDACore.local_compiler === false
@assert CUDACore.CUDA_Runtime === nothing
@assert CUDACore.CUDA_Compiler === nothing
@assert CUDACore.functional(true)
for name in (:CUDA_Runtime_jll, :CUDA_Compiler_jll, :NVPTX_LLVM_Backend_jll)
    @assert !isdefined(CUDACore, name) || getfield(CUDACore, name) === nothing
    @assert all(id.name != String(name) for id in keys(Base.loaded_modules))
end
@assert CUDACore.libcuda == (Sys.iswindows() ? "nvcuda" : "libcuda.so.1")
@assert !isdefined(CUDACore.CUDA_Driver_jll, :libcuda_compat)
@assert !CUDACore.forward_compatible_driver()
@assert isempty(CUDACore.CUDA_Driver_jll.LIBPATH_list)
for f in (CUDACore.runtime_version, CUDACore.compiler_version)
    for _ in 1:2
        try
            f()
            error("expected a missing toolkit diagnostic")
        catch err
            @assert err isa ErrorException
            @assert occursin("runtime_codegen=false", err.msg)
        end
    end
end

# Omitting artifacts is explicit; existing CLI behavior must remain the default.
args = ["--output-exe", "probe", "probe.jl"]
_, _, default = JuliaC._parse_cli_args([args; "--bundle"; "probe-bundle"])
@assert default.bundle_artifacts
_, _, no_artifacts = JuliaC._parse_cli_args([args; "--bundle"; "probe-bundle"; "--bundle-no-artifacts"])
@assert !no_artifacts.bundle_artifacts
for flags in (["--bundle-no-artifacts"],
              ["--bundle", "probe-bundle", "--bundle-no-artifacts", "--bundle-lazy-artifacts"])
    try
        JuliaC._parse_cli_args([args; flags])
        error("expected invalid bundle options")
    catch err
        @assert err isa ErrorException
        @assert occursin("--bundle-no-artifacts", err.msg)
    end
end
println("S8 sealed imports, system driver, version diagnostics and bundle CLI: PASS")
