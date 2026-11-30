# GPUArrays' broadcast kernel is local to _copyto!: resolve its singleton type
# from this pinned package version at build time, rather than retaining an owner.
function broadcast_aot_signature()
    KA = KernelAbstractions
    names = filter(n -> startswith(string(n), "#gpu_broadcast_kernel_linear#"),
                   Base.names(GPUArrays; all=true))
    F = only(getfield(GPUArrays,n) for n in names if getfield(GPUArrays,n) isa DataType)
    Base.issingletontype(F) || error("Expected singleton broadcast kernel")
    obj = KA.construct(CUDABackend(), KA.DynamicSize(), KA.DynamicSize(), F.instance)
    # the broadcast `y .= 2f0 .* x .+ y` of 1024-element Float32 vectors, as _copyto! sees it
    A = null_device_vector(Float32,1024)
    Style = CUDA.CuArrayStyle{1,CUDA.DeviceMemory}
    mul = Base.Broadcast.Broadcasted{Style}(*, (2.0f0,A))
    bc = Base.Broadcast.Broadcasted{Style}(+, (mul,A), axes(A))
    bc = Base.Broadcast.preprocess(A,bc)
    return CUDA.aot_signature(obj, (A, bc); ndrange=(1024,))
end
