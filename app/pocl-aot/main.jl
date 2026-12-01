using GPUCompiler
include("register.jl")
include("device.jl")

function check_misses()
    before = OpenCL.compilations[]
    for mode in 1:3
        missed = false
        try
            if mode == 1
                OpenCL.clfunction(DESC.f, DESC.tt; name=nothing, always_inline=true)
            elseif mode == 2
                OpenCL.clfunction(DESC.f, Tuple{}; DESC.options...)
            else
                OpenCL.clfunction(identity, DESC.tt; DESC.options...)
            end
        catch err
            err isa OpenCL.AOTCacheMiss || rethrow()
            missed = true
        end
        missed || error("Expected AOTCacheMiss")
    end
    OpenCL.compilations[] == before || error("AOT miss compiled a kernel")
    isempty(IMAGE.handles()) || error("AOT miss created native handles")
    return
end

function @main(args::Vector{String})::Cint
    GPUCompiler.RUNTIME_CODEGEN && error("Run with runtime_codegen=false")
    OpenCL.compilations[] == 0 || error("Unexpected Julia kernel compilation")
    check_misses() # before selecting or touching any OpenCL device
    "--cache-only" in args && return 0
    backend = select_pocl_cpu()
    xhost = Float32[mod(i, 13) for i in 1:513]
    yhost = Float32[mod(i, 7) for i in 1:513]
    x = CLArray{Float32,1,OpenCL.cl.SharedVirtualMemory}(xhost)
    y = CLArray{Float32,1,OpenCL.cl.SharedVirtualMemory}(yhost)
    before = OpenCL.compilations[]
    # Keep the statically chosen workgroup type visible to the host verifier.
    kernel = typeof(ENROLL_KERNEL)(backend, DESC.f)
    kernel(y, 2.0f0, x; ndrange=513)
    synchronize(backend)
    result = Array(y)
    for i in eachindex(result)
        result[i] == 2.0f0 * xhost[i] + yhost[i] || return 1
    end
    OpenCL.compilations[] == before || return 2
    length(IMAGE.handles()) == 1 || return 3
    OpenCL.unsafe_free!(x)
    OpenCL.unsafe_free!(y)
    Core.println("POCL AOT saxpy: 513 results correct; Julia kernel compilations=0; misses=3")
    return 0
end
