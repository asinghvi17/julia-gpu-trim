# Separate process: CUDA's library packages intentionally import CUDA_Runtime_jll.
using CUDA, cuBLAS, CUDACore, GPUCompiler
@assert !GPUCompiler.RUNTIME_CODEGEN
@assert CUDACore.functional(true)
@assert !CUDACore.local_toolkit
@assert !CUDACore.local_compiler
@assert cuBLAS.functional()
@assert CUDA.CUBLAS === cuBLAS
@assert cuBLAS.version() >= v"13"
println("S8 runtime_codegen=false: using CUDA and cuBLAS precompile/load PASS")
