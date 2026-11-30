using AMDGPU
using KernelAbstractions

function vadd!(z, x, y, n)
    i = (workgroupIdx().x - 1) * workgroupDim().x + workitemIdx().x
    if i <= n
        @inbounds z[i] = x[i] + y[i]
    end
    return
end

@kernel function saxpy!(y, a, x)
    i = @index(Global, Linear)
    @inbounds y[i] = a * x[i] + y[i]
end

# Exact arithmetic makes equality checks independent of fused multiply-add policy.
inputs(n=257) = (Float32[mod(i, 17) for i in 1:n],
                 Float32[mod(i, 11) for i in 1:n])

function check_vadd()
    x, y = inputs()
    dx, dy = ROCArray(x), ROCArray(y)
    dz = similar(dx)
    @roc groupsize=64 gridsize=cld(length(x), 64) vadd!(dz, dx, dy, length(x))
    result = Array(dz)
    ok = all(i -> result[i] == x[i] + y[i], eachindex(x))
    AMDGPU.unsafe_free!(dz)
    AMDGPU.unsafe_free!(dy)
    AMDGPU.unsafe_free!(dx)
    return ok
end

function check_ka()
    x, y = inputs()
    dx, dy = ROCArray(x), ROCArray(y)
    saxpy!(ROCBackend(), 64)(dy, 2f0, dx; ndrange=length(x))
    result = Array(dy)
    ok = all(i -> result[i] == 2f0 * x[i] + y[i], eachindex(x))
    AMDGPU.unsafe_free!(dy)
    AMDGPU.unsafe_free!(dx)
    return ok
end

function check_broadcast()
    x, y = inputs()
    dx, dy = ROCArray(x), ROCArray(y)
    dy .= 2f0 .* dx .+ dy
    result = Array(dy)
    ok = all(i -> result[i] == 2f0 * x[i] + y[i], eachindex(x))
    AMDGPU.unsafe_free!(dy)
    AMDGPU.unsafe_free!(dx)
    return ok
end

unregistered!(x) = nothing
@static if isdefined(AMDGPU.Compiler, :AOTCacheMiss)
    cache_miss(err) = err isa AMDGPU.Compiler.AOTCacheMiss
else
    cache_miss(err) = false
end
function check_errors()
    # In the baseline this is a JIT lookup; sealed mode must throw a typed miss.
    missed = false
    try
        AMDGPU.hipfunction(unregistered!, Tuple{Int})
    catch err
        missed = cache_miss(err)
    end
    x, y = inputs()
    dx, dy = ROCArray(x), ROCArray(y)
    dz = similar(dx)
    invalid = false
    try
        @roc groupsize=0 gridsize=1 vadd!(dz, dx, dy, length(x))
    catch err
        invalid = err isa AMDGPU.HIP.HIPError &&
            err.code in (AMDGPU.HIP.hipErrorInvalidValue, AMDGPU.HIP.hipErrorInvalidConfiguration) &&
            occursin("HIPError", sprint(showerror, err))
    end
    AMDGPU.unsafe_free!(dz)
    AMDGPU.unsafe_free!(dy)
    AMDGPU.unsafe_free!(dx)
    return (AMDGPU.GPUCompiler.RUNTIME_CODEGEN || missed) && invalid
end
