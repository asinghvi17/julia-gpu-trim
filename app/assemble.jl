using CUDA_Compiler_jll, TOML
version_output = readchomp(`$(CUDA_Compiler_jll.ptxas()) --version`)
version = match(r"V(\d+\.\d+\.\d+)", version_output)[1]
for stem in ARGS
    ptx = joinpath(@__DIR__, stem * ".ptx")
    cubin = joinpath(@__DIR__, stem * ".cubin")
    run(`$(CUDA_Compiler_jll.ptxas()) --gpu-name sm_86 --verbose $ptx -o $cubin`)
    metadata = joinpath(@__DIR__, stem * "-meta.toml")
    meta = TOML.parsefile(metadata)
    meta["capture_ptxas"] = version
    meta["capture_toolkit"] = join(split(version, '.')[1:2], '.')
    meta["min_compute_capability"] = "8.6"
    open(io -> TOML.print(io, meta; sorted=true), metadata, "w")
    println(stem, ": ", filesize(cubin), " cubin bytes")
end
