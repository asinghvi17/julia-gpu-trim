include("signatures.jl")
function capture()
    @assert get(ENV, "CUDA_VISIBLE_DEVICES", "") == "-1" "Set CUDA_VISIBLE_DEVICES=-1"
    @assert !CC._initialized[]
    outdir = joinpath(@__DIR__, "capture")
    mkpath(outdir)
    open(joinpath(outdir, "signatures.txt"), "w") do io
        for (name, kernel, args, n) in signatures()
            ndrange, workgroup, iterspace, dynamic = KA.launch_config(kernel, n, nothing)
            ctx = KA.mkcontext(kernel, ndrange, iterspace, KA.NDLaunch{Int32}())
            _, tt = KA.prepare_arguments(BACKEND, kernel.f, ctx, args)
            opts = KA.compiler_options(kernel)
            println(io, "NAME = ", name, "\nF = ", typeof(kernel.f), "\nTT = ", tt,
                "\nKA_OPTIONS = ", opts, "\nLAUNCH = NDLaunch{Int32}\nWORKGROUP = ", workgroup)
            llvm_ptx, ptxas_ptx = CC.default_ptx_versions(CC.llvm_compat(), CC.ptxas_compat())
            target = GCmp.PTXCompilerTarget(; cap=v"8.6", ptx=llvm_ptx, debuginfo=true, fastmath=false)
            params = CC.CUDACompilerParams(; sm=CC.SMVersion(v"8.6"), ptx=ptxas_ptx)
            config = GCmp.CompilerConfig(target, params; kernel=true, always_inline=false, debug_level=1)
            source = GCmp.methodinstance(typeof(kernel.f), tt)
            job = GCmp.CompilerJob(source, config)
            println(io, "CONFIG = ", config, "\nLLVM_PTX = ", llvm_ptx, "\nPTXAS_PTX = ", ptxas_ptx, '\n')
            flush(io)
            ptx = CC.emit_ptx(job)
            @assert !ptx.needs_cudadevrt
            ptxpath = joinpath(outdir, "$name.ptx")
            cubinpath = joinpath(outdir, "$name.cubin")
            write(ptxpath, ptx.asm)
            write(joinpath(outdir, name * ".entry"), ptx.entry * "\n")
            run(`$(CC.CUDA_Compiler_jll.ptxas()) -arch=sm_86 --generate-line-info -v -o $cubinpath $ptxpath`)
            println("captured ", name, " entry=", ptx.entry, " bytes=", filesize(cubinpath))
        end
    end
    @assert !CC._initialized[]
    println("Offline capture passed with zero visible GPUs and no context")
end
capture()
