using CUDACore, GPUCompiler, Test
const CUDA = CUDACore
include("kernels.jl")
include("register-cache.jl")
@test !GPUCompiler.RUNTIME_CODEGEN
@test (@inferred CUDA.aot_image(typeof(vadd!), VADD_TT, (;))) === VADD_IMAGE
@test isempty(VADD_IMAGE.kernels)
@test VADD_IMAGE.image[1:4] == UInt8[0x7f,0x45,0x4c,0x46]
@test VADD_IMAGE.arch == v"8.6" # read from the cubin
@test_throws ErrorException CUDA.AOTImage(typeof(vadd!), VADD_TT, Vector{UInt8}(codeunits(".version 6.5")))
# a cubin of another kernel does not define this entry
@test_throws ErrorException CUDA.AOTImage(typeof(vadd!), VADD_TT, read(joinpath(@__DIR__, "ka-saxpy.cubin")))
# Unknown signature and unsupported options must fail before driver/context access.
for request in [() -> CUDA.cufunction(identity, Tuple{Float32}),
                () -> CUDA.cufunction(vadd!, VADD_TT; maxregs=8)]
    err = try
        request()
        nothing
    catch err
        err
    end
    @test err isa CUDA.AOTCacheMiss
    @test sprint(showerror, err) == "AOT kernel cache miss; runtime GPU compilation is disabled"
end
@test isempty(VADD_IMAGE.kernels)
println("AOT registry hit inference, ELF payload/entry/SM checks, signature miss and option miss passed without a GPU")

if isdefined(CUDA, :AOTCompatibilityError)
    @test VADD_IMAGE.toolkit == v"13.3.73"
    @test VADD_IMAGE.min_capability == v"8.6"
    @test CUDA.check_aot_compatibility(VADD_IMAGE, v"13.0", v"8.6") === nothing
    for (driver, cap, reason) in ((v"12.9", v"8.6", :driver),
                                   (v"13.4", v"8.0", :compute_capability),
                                   (v"13.4", v"9.0", :compute_capability))
        err = try
            CUDA.check_aot_compatibility(VADD_IMAGE, driver, cap)
        catch err
            err
        end
        @test err isa CUDA.AOTCompatibilityError
        @test err.reason === reason
        @test occursin("captured with toolkit 13.3.73", sprint(showerror, err))
    end
    println("S8 capture/driver and compute capability diagnostics: PASS")
end

# Legacy CUT enrollment still works in a sealed process without capture metadata.
const LEGACY_IMAGE = CUDA.AOTImage(typeof(vadd!), VADD_TT, read(joinpath(@__DIR__, "vadd.cubin")))
CUDA.aot_image(::Type{typeof(vadd!)}, ::Type{VADD_TT}, ::NamedTuple{(:legacy,),Tuple{Bool}}) = LEGACY_IMAGE
@test (@inferred CUDA.aot_image(typeof(vadd!), VADD_TT, (; legacy=true))) === LEGACY_IMAGE
@test LEGACY_IMAGE.arch == v"8.6"
@test isempty(LEGACY_IMAGE.kernels)
if isdefined(CUDA, :AOTCompatibilityError)
    @test LEGACY_IMAGE.toolkit == v"0"
    @test LEGACY_IMAGE.min_capability == v"8.6"
    for driver in (v"10.0", v"12.9", v"13.4")
        @test CUDA.check_aot_compatibility(LEGACY_IMAGE, driver, v"8.6") === nothing
        @test CUDA.check_aot_compatibility(LEGACY_IMAGE, driver, v"8.9") === nothing
        for cap in (v"8.0", v"9.0")
            err = try
                CUDA.check_aot_compatibility(LEGACY_IMAGE, driver, cap)
            catch err
                err
            end
            @test err isa CUDA.AOTCompatibilityError
            @test err.reason === :compute_capability
        end
    end
    # If the ELF header has no SM, neither capture requirement is known.
    no_sm = copy(LEGACY_IMAGE.image)
    no_sm[(no_sm[5] == 2 ? 0x30 : 0x24) + 2] = 0
    unknown = CUDA.AOTImage(typeof(vadd!), VADD_TT, no_sm)
    @test unknown.arch == v"0"
    @test CUDA.check_aot_compatibility(unknown, v"10.0", v"9.0") === nothing
    println("S8 three-argument sealed registration and optional capture checks: PASS")
end
