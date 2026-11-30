# Shared by the offline kernel capture and the ordinary CUDA launcher.
function vadd!(c, a, b, n)
    i = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
    if i <= n
        @inbounds c[i] = a[i] + b[i]
    end
    return
end
