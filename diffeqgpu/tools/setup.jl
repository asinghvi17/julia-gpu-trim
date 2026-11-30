# Set up the cut-down sources and the sealed environment next to this repository's outputs:
#
#   julia +1.13 diffeqgpu/tools/setup.jl <root>
#
# creates <root>/src/<pkg> (pristine release sources with the CUT patches applied),
# <root>/environment (the sealed environment, path deps
# into ../src) and <root>/jit-env (the same with runtime_codegen=true). Packages and
# artifacts are installed into the default (shared) depot; nothing else is downloaded.
# Requires `git apply`. Scratch commits and identity overrides from the supplied setup
# are omitted to respect the factory task-branch and git-identity rules.
using Pkg
root = abspath(ARGS[1])
outputs = normpath(joinpath(@__DIR__, "..", ".."))
boot, src, env, jit = joinpath.(root, ("boot", "src", "environment", "jit-env"))
mkpath.((boot, src))

# Preferences first, so CUDA_Runtime_jll's platform augmentation selects CUDA 13.3.
cp(joinpath(outputs, "environment", "LocalPreferences.toml"), joinpath(boot, "LocalPreferences.toml"); force=true)
Pkg.activate(boot)
versions = [("CUDACore","6.5.1"),("GPUCompiler","2.25.0"),("LLVM","10.8.1"),
    ("KernelAbstractions","0.10.9"),("GPUArrays","12.3.0"),("GPUToolbox","3.7.0"),
    ("JLLWrappers","1.8.0"),("LazyJLLWrappers","1.2.7"),("CUDA_Driver_jll","13.5.0+1"),
    ("JuliaC","0.3.12"),("CUDA_Runtime_jll","0.25.0+3"),("CUDA_Compiler_jll","0.6.8+0")]
Pkg.add([PackageSpec(name=n, version=VersionNumber(v)) for (n,v) in versions])
Pkg.add(["Preferences", "KernelInterface"])
for (n,v) in versions
    dep = only(d for d in values(Pkg.dependencies()) if d.name == n)
    @assert dep.version == VersionNumber(v) "$n: $(dep.version) != $v"
end

# the pristine sources with the patches applied
patched = ["GPUCompiler","GPUArrays","GPUToolbox","CUDACore","CUDA_Driver_jll","KernelAbstractions"]
for name in [patched; "JLLWrappers"; "LazyJLLWrappers"]
    dep = only(d for d in values(Pkg.dependencies()) if d.name == name)
    dest = joinpath(src, name)
    ispath(dest) && error("Refusing to overwrite " * dest)
    cp(dep.source, dest)
    for (dir, _, files) in walkdir(dest), file in files
        p = joinpath(dir, file); chmod(p, filemode(p) | 0o200)
    end
    println("pristine $name $(dep.version)")
    git(args...) = run(`git -C $dest $args`)
    if name in patched
        patch = only(filter(f -> occursin("-$name-", f), readdir(joinpath(outputs, "patches", "cuda"); join=true)))
        git("apply", "--check", patch); git("apply", patch)
        println("APPLIED ", basename(patch))
    end
end

# the sealed environment, and a twin with runtime codegen for capture scripts and JIT checks
for file in ("Project.toml", "Manifest.toml", "LocalPreferences.toml")
    mkpath(env); cp(joinpath(outputs, "environment", file), joinpath(env, file); force=true)
end
Pkg.activate(env); Pkg.instantiate(); Pkg.status()
cp(env, jit)
Pkg.activate(jit)
using Preferences
set_preferences!("GPUCompiler", "runtime_codegen" => true; force=true)
println("sealed environment: ", env, "\nJIT environment:    ", jit)
