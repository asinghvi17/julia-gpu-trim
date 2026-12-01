# Set up the cut-down sources and environments in a separate work directory:
#
#   julia +1.13 --project=<any> tools/setup.jl <root>
# Add --s8 to apply the optional driver-only CUDA and artifact-free JuliaC patches.
#
# creates <root>/src/<pkg> (pristine release sources with the CUT patches applied, as git
# repositories with a `pristine` tag), <root>/environment (the sealed environment, path deps
# into ../src) and <root>/jit-env (the same with runtime_codegen=true). Packages and
# artifacts are installed into the default (shared) depot; nothing else is downloaded.
# Requires `git` and `patch`-free `git apply`.
using Pkg
root = abspath(ARGS[1])
s8 = "--s8" in ARGS[2:end]
outputs = normpath(joinpath(@__DIR__, ".."))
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

# the pristine sources, as git repositories, with the patches applied
patched = ["GPUCompiler","GPUArrays","GPUToolbox","CUDACore","CUDA_Driver_jll","KernelAbstractions"]
for name in [patched; "JLLWrappers"; "LazyJLLWrappers"; (s8 ? ["JuliaC"] : String[])]
    dep = only(d for d in values(Pkg.dependencies()) if d.name == name)
    @assert bytes2hex(Pkg.GitTools.tree_hash(dep.source)) == string(dep.tree_hash) "$name source differs from the release tree"
    dest = joinpath(src, name)
    ispath(dest) && error("Refusing to overwrite " * dest)
    cp(dep.source, dest)
    for (dir, _, files) in walkdir(dest), file in files
        p = joinpath(dir, file); chmod(p, filemode(p) | 0o200)
    end
    git(args...) = run(`git -C $dest $args`)
    git("init", "-q"); git("add", "-A"); git("commit", "-q", "-m", "pristine $name $(dep.version)"); git("tag", "pristine")
    if name in patched
        patch = only(filter(f -> occursin("-$name-", f), readdir(joinpath(outputs, "patches", "cuda"); join=true)))
        git("apply", patch); git("add", "-A"); git("commit", "-q", "-m", "CUT: " * basename(patch))
    end
    if s8
        for patch in sort(readdir(joinpath(outputs, "patches"); join=true))
            endswith(patch, ".patch") && occursin("-$name-", basename(patch)) || continue
            startswith(basename(patch), "S8-") || continue
            git("apply", patch)
            git("add", "-A"); git("commit", "-q", "-m", "S8: " * basename(patch))
        end
    end
end

# the sealed environment, and a twin with runtime codegen for capture scripts and JIT checks
for file in ("Project.toml", "Manifest.toml", "LocalPreferences.toml")
    mkpath(env); cp(joinpath(outputs, s8 ? "environment-s8" : "environment", file), joinpath(env, file); force=true)
end
Pkg.activate(env); Pkg.instantiate(); Pkg.status()
cp(env, jit)
Pkg.activate(jit)
using Preferences
set_preferences!("GPUCompiler", "runtime_codegen" => true; force=true)
println("sealed environment: ", env, "\nJIT environment:    ", jit)
