using pocl_jll
function select_pocl_cpu()
    platform = only(filter(p -> occursin("portable computing language", lowercase(p.name)),
                           OpenCL.cl.platforms()))
    device = first(filter(d -> d.device_type === :cpu, OpenCL.cl.devices(platform)))
    task_local_storage(:CLDevice, device)
    OpenCL.cl.device!(device)
    OpenCL.program_backend!(:spirv)
    return OpenCLBackend(platform)
end
