using KernelAbstractions

@kernel function saxpy!(y, a, @Const(x))
    i = @index(Global, Linear)
    @inbounds y[i] = a * x[i] + y[i]
end

# One power-of-two workgroup per output; barriers must be reached by every lane.
@kernel function reduce_groups!(out, @Const(x))
    i = @index(Global, Linear)
    l = @index(Local, Linear)
    g = @index(Group, Linear)
    scratch = @localmem eltype(x) (64,)
    @inbounds scratch[l] = x[i]
    @synchronize
    stride = 32
    while stride > 0
        if l <= stride
            @inbounds scratch[l] += scratch[l + stride]
        end
        @synchronize
        stride ÷= 2
    end
    if l == 1
        @inbounds out[g] = scratch[1]
    end
end

@kernel function reverse_groups!(out, @Const(x))
    i = @index(Global, Linear)
    l = @index(Local, Linear)
    tile = @localmem eltype(x) (64,)
    @inbounds tile[l] = x[i]
    @synchronize
    @inbounds out[i] = tile[65 - l]
end
