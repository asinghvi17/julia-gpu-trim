# The enrolled sm_86 cubin follows CUDA's same-major, forward-minor rule.
nvidia_image_matches(cap::VersionNumber) = cap.major == 8 && cap >= v"8.6"

function nvidia_usable()
    C = NvidiaLane.CUDA
    C.has_cuda_gpu() || return false
    cap = C.capability(C.CuDevice(0))
    # Test hook can only reject a device, never permit an incompatible image.
    get(ENV, "DUAL_TEST_UNSUPPORTED_NVIDIA", "") == "1" && return false
    return nvidia_image_matches(cap)
end

function amd_usable()
    # DUAL-01 checks ordinal zero's gfx1200 ISA without creating a context.
    AmdLane.AMDGPU.functional() || return false
    return get(ENV, "DUAL_TEST_UNSUPPORTED_AMD", "") != "1"
end
