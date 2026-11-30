# Run against tests/probe-hip.c only, with DUAL_TEST_HIP_ARCH set explicitly.
using AMDGPU, Test
arch = ENV["DUAL_TEST_HIP_ARCH"]
expected = arch == "gfx1200" || startswith(arch, "gfx1200:")
@test AMDGPU.functional() == expected
@test AMDGPU.functional(:hip) == expected
@test isempty(AMDGPU.HIP.CONTEXTS.payload)
@test isempty(AMDGPU.HIP.ALL_DEVICES)
@test AMDGPU.HIP.DEFAULT_DEVICE[] === nothing
@test isempty(AMDGPU.HIP.STREAM_POOLS)
@test isempty(AMDGPU.Mem.MEMORY_POOLS.payload)
@test isempty(AMDGPU.MEMORY_STATS.payload)
println("sealed probe architecture check PASS: ", arch)
