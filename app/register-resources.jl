# Build-time enrollment of the exact array type used by the sealed programs.
const VADD_ARRAY_TYPE = CUDA.CuArray{Float32,1,CUDA.DeviceMemory}
CUDA.aot_extra_kinds() = CUDA.aot_array_kinds(VADD_ARRAY_TYPE)
