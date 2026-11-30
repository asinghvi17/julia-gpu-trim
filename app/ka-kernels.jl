using KernelAbstractions
@kernel function ka_saxpy!(y, a, @Const(x))
    i = @index(Global, Linear)
    @inbounds y[i] = a * x[i] + y[i]
end
