using CUDA_Compiler_jll
for stem in ARGS
    ptx = joinpath(@__DIR__, stem * ".ptx")
    cubin = joinpath(@__DIR__, stem * ".cubin")
    run(`$(CUDA_Compiler_jll.ptxas()) --gpu-name sm_86 --verbose $ptx -o $cubin`)
    println(stem, ": ", filesize(cubin), " cubin bytes")
end
