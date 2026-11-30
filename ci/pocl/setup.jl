# Run after tools/setup.jl. Keep the patched packages fixed while adding CPU backends.
using Pkg, TOML
root = abspath(ARGS[1])
Pkg.activate(joinpath(root, "jit-env"))
for name in ("GPUCompiler", "GPUArrays", "GPUToolbox", "CUDACore", "KernelAbstractions", "CUDA_Driver_jll")
    dep = only(d for d in values(Pkg.dependencies()) if d.name == name)
    @assert startswith(realpath(dep.source), realpath(joinpath(root, "src")))
end
Pkg.add([PackageSpec(name="OpenCL", version=v"1.0.0"),
         PackageSpec(name="pocl_jll", version=v"7.2.2+21"),
         PackageSpec(name="FileCheck", version=v"1.2.0"),
         PackageSpec(name="ScopedValues", version=v"1.6.2"),
         PackageSpec(name="SPIRV_LLVM_Translator_jll", version=v"23.1.4+5"),
         PackageSpec(name="SPIRV_LLVM_Backend_jll", version=v"23.1.4+6"),
         PackageSpec(name="SPIRV_Tools_jll", version=v"2025.4.0+0")];
        preserve=Pkg.PRESERVE_ALL)
deps = Pkg.dependencies()
for (name, version) in [("GPUCompiler",v"2.25.0"), ("GPUArrays",v"12.3.0"),
                        ("KernelAbstractions",v"0.10.9"), ("GPUToolbox",v"3.7.0"),
                        ("CUDACore",v"6.5.1"), ("CUDA_Driver_jll",v"13.5.0+1")]
    @assert only(d for d in values(deps) if d.name == name).version == version
end
println("POCL JIT environment ready")
