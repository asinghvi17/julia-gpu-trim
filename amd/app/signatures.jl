# Build/capture only: these null arrays are descriptors, never launched or dereferenced.
null_vector(n=257) = AMDGPU.ROCDeviceArray((n,),
    reinterpret(Core.LLVMPtr{Float32,AMDGPU.AS.Global}, UInt(0)))

function broadcast_signature(launch)
    KA = KernelAbstractions
    names = filter(n -> startswith(string(n), "#gpu_broadcast_kernel_linear#"),
                   Base.names(AMDGPU.GPUArrays; all=true))
    F = only(getfield(AMDGPU.GPUArrays,n) for n in names
             if getfield(AMDGPU.GPUArrays,n) isa DataType)
    Base.issingletontype(F) || error("Expected singleton broadcast kernel")
    obj = KA.construct(ROCBackend(), KA.DynamicSize(), KA.DynamicSize(), F.instance)
    A = null_vector()
    Style = AMDGPU.ROCArrayStyle{1,AMDGPU.Mem.HIPBuffer}
    mul = Base.Broadcast.Broadcasted{Style}(*, (2f0,A))
    bc = Base.Broadcast.Broadcasted{Style}(+, (mul,A), axes(A))
    bc = Base.Broadcast.preprocess(A,bc)
    return AMDGPU.Compiler.aot_signature(obj, (A,bc); ndrange=(257,), launch)
end

function signatures()
    A = null_vector()
    result = Any[(label="vadd", f=vadd!, tt=Tuple{typeof(A),typeof(A),typeof(A),Int}, options=(;))]
    obj = saxpy!(ROCBackend(), 64)
    for (name, launch) in (("nd32",KernelAbstractions.NDLaunch{Int32}()),
                           ("nd64",KernelAbstractions.NDLaunch{Int}()),
                           ("linear32",KernelAbstractions.LinearLaunch{Int32}()),
                           ("linear64",KernelAbstractions.LinearLaunch{Int}()))
        ka = AMDGPU.Compiler.aot_signature(obj, (A,2f0,A); ndrange=257, launch)
        push!(result, (; label="ka-"*name, ka...))
        bc = broadcast_signature(launch)
        push!(result, (; label="broadcast-"*name, bc...))
    end
    return result
end
