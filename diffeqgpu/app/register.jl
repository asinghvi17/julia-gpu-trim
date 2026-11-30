using CUDACore
# Derive the exact hidden KA metadata/TT without selecting a device or context.
include("signatures.jl")
@assert !CC.GPUCompiler.RUNTIME_CODEGEN
const LV_SIGNATURES = map(signatures()) do (name, kernel, args, n)
    desc = CC.aot_signature(kernel, args; ndrange=n)
    tt, options = desc.tt, desc.options
    (; name, kernel, tt, options)
end
for desc in LV_SIGNATURES
    name, kernel, tt, options = desc.name, desc.kernel, desc.tt, desc.options
    image = CC.AOTImage(typeof(kernel.f), tt,
        read(joinpath(@__DIR__, "capture", name * ".cubin")))
    @assert image.entry == strip(read(joinpath(@__DIR__, "capture", name * ".entry"), String))
    @assert image.arch == v"8.6"
    image_name = Symbol("LV_IMAGE_", name)
    @eval const $image_name = $image
    @eval function CC.aot_image(::Type{typeof($kernel.f)}, ::Type{$tt}, opts::$(typeof(options)))
        opts == $options || throw(CC.AOTCacheMiss(typeof($kernel.f), $tt, opts))
        return $image_name
    end
end
const LV_PROBLEM_TYPE = typeof(DiffEqGPU._adapt_kernel_problem(BACKEND,
    DiffEqGPU.make_prob_compatible(LVSweep.problem().prob)))
const LV_ARRAY_TYPES = (CC.CuArray{LV_PROBLEM_TYPE,1,CC.DeviceMemory},
    CC.CuArray{Float32,2,CC.DeviceMemory},
    CC.CuArray{typeof(LVSweep.U0),2,CC.DeviceMemory})
const LV_RESOURCE_KINDS = (CC.aot_array_kinds(LV_ARRAY_TYPES[1])...,
    CC.aot_array_kinds(LV_ARRAY_TYPES[2])..., CC.aot_array_kinds(LV_ARRAY_TYPES[3])...)
CC.aot_extra_kinds() = LV_RESOURCE_KINDS
