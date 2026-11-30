# Julia 1.13.4; use the shared depot. No local registry or depot is created.
using Pkg
using TOML

root = abspath(ARGS[1])
baseline = length(ARGS) > 1 && ARGS[2] == "baseline"
env = joinpath(root, "environment")
src = joinpath(root, "src")
mkpath(env)
mkpath(src)
Pkg.activate(env)
versions = ["AMDGPU"=>v"2.13.1", "GPUCompiler"=>v"2.25.0",
    "GPUArrays"=>v"12.3.0", "GPUToolbox"=>v"3.7.0",
    "KernelAbstractions"=>v"0.10.9", "LLVM"=>v"10.8.1", "JuliaC"=>v"0.3.12",
    "ROCm_Runtime"=>v"10.2.1", "ROCm_Runtime_Discovery"=>v"0.1.0",
    "AMDGPU_LLVM_Backend_jll"=>v"23.1.6+1", "CEnum"=>v"1.0.0",
    "CompilerCaching"=>v"0.4.5"]
Pkg.add([PackageSpec(; name, version) for (name, version) in versions])
Pkg.add("Preferences")

patched = ["AMDGPU", "GPUCompiler", "GPUArrays", "GPUToolbox", "KernelAbstractions"]
repo = normpath(joinpath(@__DIR__, "..", ".."))
patches = [joinpath(repo, "patches", "cuda", f) for f in readdir(joinpath(repo, "patches", "cuda"))
    if occursin(r"^CUT-0[1236]-", f)]
append!(patches, [joinpath(repo, "patches", "amdgpu", f) for f in readdir(joinpath(repo, "patches", "amdgpu"))
    if endswith(f, ".patch")])
for name in patched
    dep = only(d for d in values(Pkg.dependencies()) if d.name == name)
    dest = joinpath(src, name)
    ispath(dest) && error("Refusing to overwrite $dest")
    cp(dep.source, dest)
    mkpath(joinpath(root,"pristine"))
    cp(dep.source, joinpath(root,"pristine",name))
    for (dir, _, files) in walkdir(dest), file in files
        p = joinpath(dir, file)
        chmod(p, filemode(p) | 0o200)
    end
    for file in sort(patches)
        endswith(file, ".patch") && occursin("-$name-", basename(file)) || continue
        baseline && occursin(r"^AMD-0[45]-", basename(file)) && continue
        run(Cmd(`patch -p1 --batch -i $file`; dir=dest))
    end
end
Pkg.develop([PackageSpec(path=joinpath(src, name)) for name in patched])
using Preferences
set_preferences!("GPUCompiler", "runtime_codegen"=>false; force=true)
cp(env, joinpath(root,"jit-env"))
Pkg.activate(joinpath(root,"jit-env"))
set_preferences!("GPUCompiler", "runtime_codegen"=>true; force=true)
Pkg.activate(env)
println("Environment ready: ", env)
