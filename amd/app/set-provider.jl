# Build-time policy; use the shared depot. Does not import AMDGPU or create a context.
using Preferences
using UUIDs
provider = only(ARGS)
library = if provider == "system"
    "libamdhip64.so.7"
elseif provider == "artifact"
    using ROCm_Runtime
    ROCm_Runtime.is_available() || error("No ROCm artifact is available")
    ROCm_Runtime.libamdhip64
else
    error("Expected system or artifact")
end
set_preferences!(UUID("21141c5a-9bdb-4563-92ae-f87d6854732e"),
    "sealed_hip_library"=>library; force=true)
println("Sealed HIP provider: ", library)
