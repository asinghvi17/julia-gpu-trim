using pocl_jll
function select_pocl_cpu()
    candidates = [(p, d) for p in OpenCL.cl.platforms()
                  if occursin("portable computing language", lowercase(p.name))
                  for d in OpenCL.cl.devices(p) if d.device_type === :cpu]
    isempty(candidates) && error("No POCL CPU device found; set POCL_CACHE_DIR to a writable directory and check the POCL installation")
    platform, device = first(candidates)
    task_local_storage(:CLDevice, device)
    OpenCL.cl.device!(device)
    OpenCL.program_backend!(:spirv)
    return OpenCLBackend(platform)
end
