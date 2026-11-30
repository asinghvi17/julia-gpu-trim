# CPU-side registry validation: no device/context allocation is needed.
include("kernels.jl")
include("register.jl")
using Test

C = AMDGPU.Compiler
@assert !AMDGPU.GPUCompiler.RUNTIME_CODEGEN
@assert isempty(AMDGPU.HIP.CONTEXTS.payload)
@test_throws C.AOTCacheMiss AMDGPU.hipfunction(unregistered!, Tuple{Int})
@assert isempty(AMDGPU.HIP.CONTEXTS.payload)
@test C.aot_options((; name="ignored", b=2, a=1)) == C.aot_options((; a=1,b=2))

desc = first(signatures())
F, TT = typeof(desc.f), desc.tt
image = C.aot_image(F,TT,(;))
@test image.handles.value === nothing
@test_throws C.AOTCacheMiss AMDGPU.hipfunction(desc.f, TT; unsafe_fp_atomics=false)
@test_throws C.AOTCacheMiss AMDGPU.hipfunction(desc.f, Tuple{Int})
@test_throws ArgumentError C.AOTImage(F, TT, UInt8[], image.entry, "gfx1200", image.sites)
@test_throws ArgumentError C.AOTImage(F, TT, image.image, "wrong_entry", "gfx1200", image.sites)
wrong_arch = copy(image.image)
wrong_arch[49] = 0x49
@test_throws ArgumentError C.AOTImage(F, TT, wrong_arch, image.entry, "gfx1200", image.sites)
@assert isempty(AMDGPU.HIP.CONTEXTS.payload)
println("Cache keys, typed misses, image validation and device-free registration passed")
