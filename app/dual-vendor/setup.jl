# Reconstruct both validated profiles in one environment, using the shared depot.
using Pkg, TOML
root = abspath(only(ARGS))
repo = normpath(joinpath(@__DIR__, "../.."))
env = joinpath(root, "environment")
src = joinpath(root, "src")
ispath(src) && error("Refusing to overwrite $src")
mkpath(env)
mkpath(src)
# Give the extension preference a UUID, as in the validated CUDA project.
open(joinpath(env, "Project.toml"), "w") do io
    TOML.print(io, Dict("extras"=>Dict(
        "CUDACoreExt"=>"8355281b-1eec-5d17-8577-912bb78cd000",
        "AMDGPUExt"=>"544445f2-3e6b-5af9-8f9e-b89ccd7b6554")))
end
cp(joinpath(repo, "environment/LocalPreferences.toml"), joinpath(env, "LocalPreferences.toml"))
open(joinpath(env, "LocalPreferences.toml"), "a") do io
    write(io, "\n[AMDGPUExt]\nprecompile_workload = false\n")
end
Pkg.activate(env)
versions = ["CUDA"=>v"6.5.1", "CUDACore"=>v"6.5.1", "AMDGPU"=>v"2.13.1",
    "GPUCompiler"=>v"2.25.0", "GPUArrays"=>v"12.3.0", "GPUToolbox"=>v"3.7.0",
    "KernelAbstractions"=>v"0.10.9", "LLVM"=>v"10.8.1", "JuliaC"=>v"0.3.12",
    "ROCm_Runtime"=>v"10.2.1", "ROCm_Runtime_Discovery"=>v"0.1.0",
    "AMDGPU_LLVM_Backend_jll"=>v"23.1.6+1", "CEnum"=>v"1.0.0",
    "CompilerCaching"=>v"0.4.5", "JLLWrappers"=>v"1.8.0", "LazyJLLWrappers"=>v"1.2.7",
    "CUDA_Driver_jll"=>v"13.5.0+1", "CUDA_Runtime_jll"=>v"0.25.0+3",
    "CUDA_Compiler_jll"=>v"0.6.8+0", "AcceleratedKernels"=>v"0.5.14",
    "Preferences"=>v"1.6.1", "KernelInterface"=>v"0.4.7"]
Pkg.add([PackageSpec(; name, version) for (name, version) in versions])
patches = String[]
for dir in ("cuda", "amdgpu", "dual")
    append!(patches, sort(filter(f -> endswith(f, ".patch"),
        readdir(joinpath(repo, "patches", dir); join=true))))
end
patched = ["GPUCompiler", "GPUArrays", "GPUToolbox", "CUDACore", "CUDA_Driver_jll",
    "KernelAbstractions", "AMDGPU"]
for name in patched
    dep = only(d for d in values(Pkg.dependencies()) if d.name == name)
    @assert bytes2hex(Pkg.GitTools.tree_hash(dep.source)) == string(dep.tree_hash)
    dest = joinpath(src, name)
    cp(dep.source, dest)
    for (dir, _, files) in walkdir(dest), file in files
        p = joinpath(dir, file)
        chmod(p, filemode(p) | 0o200)
    end
    for patch in patches
        occursin("-$name-", basename(patch)) || continue
        run(Cmd(`git apply --check $patch`; dir=dest))
        run(Cmd(`git apply $patch`; dir=dest))
        println("Applied cleanly: ", basename(patch))
    end
end
Pkg.develop([PackageSpec(path=joinpath(src, name)) for name in patched])
using Preferences
set_preferences!("GPUCompiler", "runtime_codegen"=>false; force=true)
set_preferences!("AMDGPU", "sealed_hip_library"=>"libamdhip64.so.7"; force=true)
cp(env, joinpath(root, "jit-env"))
Pkg.activate(joinpath(root, "jit-env"))
set_preferences!("GPUCompiler", "runtime_codegen"=>true; force=true)
Pkg.activate(env)
Pkg.status()
