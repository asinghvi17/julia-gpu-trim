# Separate from the legacy POCL lane: no CUDA packages or baseline changes.
using Pkg, TOML
root = abspath(ARGS[1])
repo = normpath(joinpath(@__DIR__, "../.."))
ENV["JULIA_PKG_PRECOMPILE_AUTO"] = "0"
ENV["JULIA_NUM_PRECOMPILE_TASKS"] = "1"
Pkg.activate(joinpath(root, "boot"))
pins = [("OpenCL", "1.0.0"), ("GPUCompiler", "2.25.0"),
        ("GPUArrays", "12.3.0"), ("GPUToolbox", "3.7.0"),
        ("KernelAbstractions", "0.10.9"), ("LLVM", "10.8.1"),
        ("JuliaC", "0.3.12"), ("pocl_jll", "7.2.2+21"),
        ("OpenCL_jll", "2024.10.24+1"), ("LazyJLLWrappers", "1.2.7"),
        ("SPIRVIntrinsics", "1.6.1")]
Pkg.add([PackageSpec(name=n, version=VersionNumber(v)) for (n,v) in pins])
Pkg.add(["Preferences", "KernelInterface"])
deps = Pkg.dependencies()
shared = ["GPUCompiler", "GPUArrays", "GPUToolbox", "KernelAbstractions"]
names = [shared; "OpenCL"; "OpenCL_jll"; "LazyJLLWrappers"]
for name in names
    dep = only(d for d in values(deps) if d.name == name)
    @assert bytes2hex(Pkg.GitTools.tree_hash(dep.source)) == string(dep.tree_hash)
    dest = joinpath(root, "src", name)
    ispath(dest) && error("Refusing to overwrite $dest")
    mkpath(dirname(dest))
    cp(dep.source, dest)
    for (dir, _, files) in walkdir(dest), file in files
        p = joinpath(dir, file)
        chmod(p, filemode(p) | 0o200)
    end
    patchdir = joinpath(repo, "patches", name in shared ? "cuda" : "opencl")
    for patch in sort(filter(p -> occursin("-$name-", p), readdir(patchdir; join=true)))
        run(`git -C $dest apply $patch`)
    end
end
for mode in ("jit-env", "environment")
    dest = joinpath(root, mode)
    cp(joinpath(root, "boot"), dest)
    Pkg.activate(dest)
    Pkg.develop([PackageSpec(path=joinpath(root, "src", n)) for n in names])
    # Preferences are written before any of the patched modules is loaded.
    open(joinpath(dest, "LocalPreferences.toml"), "w") do io
        TOML.print(io, Dict("GPUCompiler" => Dict("runtime_codegen" => mode == "jit-env"),
                           "LazyJLLWrappers" => Dict("lazy_libraries" => false)))
    end
end
println("POCL AOT environments ready at ", root)
