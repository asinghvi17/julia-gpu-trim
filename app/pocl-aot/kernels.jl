using OpenCL, KernelAbstractions

@kernel function saxpy!(y, a, @Const(x))
    i = @index(Global, Linear)
    @inbounds y[i] = a * x[i] + y[i]
end

# A value with the real device ABI but no allocation or live context, suitable
# for enrollment while building the image. Do not dereference this pointer.
const NULL_VECTOR = CLDeviceArray{Float32,1,OpenCL.AS.CrossWorkgroup}(
    (513,), Core.LLVMPtr{Float32,OpenCL.AS.CrossWorkgroup}(0), 513 * sizeof(Float32))
const ENROLL_BACKEND = OpenCLBackend(OpenCL.cl.Platform(C_NULL))
const ENROLL_KERNEL = saxpy!(ENROLL_BACKEND, 64)
const DESC = OpenCL.aot_signature(ENROLL_KERNEL,
                                (NULL_VECTOR, 2.0f0, NULL_VECTOR); ndrange=513)
