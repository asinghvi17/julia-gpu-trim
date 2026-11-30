using Test, CUDACore, GPUArrays, GPUCompiler
const CUDA = CUDACore
const calls = Int[]
mutable struct MockResource
    id::Int
end
mutable struct OtherResource
    id::Int
end
for T in (MockResource, OtherResource)
    @eval function CUDA.release_now(r::$T)
        @assert !GC.in_finalizer()
        push!(calls, r.id)
        nothing
    end
end
mutable struct ActionState
    id::Int
    fail::Bool
    next::Union{Nothing,ActionState}
end
function cleanup!(state::ActionState)
    @assert !GC.in_finalizer()
    push!(calls, state.id)
    if state.next !== nothing
        CUDA.hold!(CUDA.ReleaseAction(cleanup!, state.next, nothing, true))
    end
    state.fail && error("mock cleanup failure")
    nothing
end
const MockAction = CUDA.ReleaseAction{typeof(cleanup!),ActionState}
struct MockMemory <: CUDA.AbstractMemory
    ctx::CUDA.CuContext
    freed::Threads.Atomic{Int}
end
Base.sizeof(::MockMemory) = 1
CUDA.release_now(m::CUDA.Managed{MockMemory}) =
    (Threads.atomic_add!(m.mem.freed,1); nothing)
function fresh_managed()
    # A bit-pattern sentinel, only stored in the mock. No driver call ever receives it.
    ctx = reinterpret(CUDA.CuContext, zeros(UInt8,sizeof(CUDA.CuContext)))[1]
    CUDA.Managed(MockMemory(ctx,Threads.Atomic{Int}(0)); stream=CUDA.default_stream(),
                 synchronizing=false, dirty=false)
end
create_handle(key) = key+100
destroy_handle(key,handle) = (push!(calls,handle); nothing)
const handle_cache = CUDA.HandleCache{Int,Int}(create_handle,destroy_handle)
const HC = typeof(handle_cache)
CUDA.aot_extra_kinds() = (Val(MockResource), Val(OtherResource), Val(MockAction),
    Val(CUDA.Managed{MockMemory}),
    Val(CUDA.ReleaseAction{typeof(CUDA.return_handle_args!),Tuple{HC,Int,Int}}),
    Val(CUDA.ReleaseAction{typeof(CUDA.return_handle_args!),Tuple{HC,Int}}),
    Val(CUDA.ReleaseAction{typeof(CUDA.destroy_handle_args!),Tuple{HC,Int,Int}}))
struct MockReclaimable <: CUDA.Reclaimable end
CUDA.drop!(::MockReclaimable) = (push!(calls, 80); nothing)
CUDA.purge!(::MockReclaimable) = (push!(calls, 81); nothing)

@testset "asynchronous finalization and bounded draining" begin
    r = CUDA.resource_finalizer(MockResource(1))
    finalize(r)
    @test isempty(calls)
    @test CUDA.drain_retired(1) == 1
    @test calls == [1]
    empty!(calls)
    for i in 2:5
        r = i % 2 == 0 ? MockResource(i) : OtherResource(i)
        CUDA.resource_finalizer(r)
        finalize(r)
    end
    @test isempty(calls)
    @test CUDA.drain_retired(2) == 2
    @test length(calls) == 2
    @test CUDA.drain_retired() == 2
    @test sort(calls) == collect(2:5)
    empty!(calls)
    r = CUDA.resource_finalizer(MockResource(6))
    CUDA.active_captures[] += 1
    try
        finalize(r)
        @test CUDA.drain_retired() == 0
        @test isempty(calls)
    finally
        CUDA.active_captures[] -= 1
    end
    @test CUDA.drain_retired() == 1
    @test calls == [6]
end

@testset "held callback semantics" begin
    empty!(calls)
    state = ActionState(10, false, nothing)
    CUDA.defer_release(cleanup!, state; blocking=true)
    @test isempty(calls)
    CUDA.release_held!()
    @test isempty(calls)
    CUDA.release_held!(reclaim=true)
    @test calls == [10]
    empty!(calls)
    # A callback that holds another action must leave it for the next snapshot.
    second = ActionState(12, false, nothing)
    CUDA.hold!(CUDA.ReleaseAction(cleanup!, ActionState(11, false, second), nothing, true))
    CUDA.release_held!(reclaim=true)
    @test calls == [11]
    CUDA.release_held!(reclaim=true)
    @test calls == [11,12]
    empty!(calls)
    for id in (13,14)
        CUDA.hold!(CUDA.ReleaseAction(cleanup!, ActionState(id,false,nothing), nothing, true))
    end
    CUDA.release_held!(reclaim=true, select=a -> a.obj isa ActionState && a.obj.id == 14)
    @test calls == [14]
    CUDA.release_held!(reclaim=true)
    @test calls == [14,13]
    empty!(calls)
    # Failure keeps the object alive, and never retries a possibly partial cleanup.
    failed = ActionState(15, true, nothing)
    weak = WeakRef(failed)
    if GPUCompiler.RUNTIME_CODEGEN
        @test_logs (:error, "Failed to release a GPU resource; keeping it alive") !CUDA.attempt_release(CUDA.ReleaseAction(cleanup!,failed,nothing,true))
    else
        # (reported on stderr instead; see app/p2-release-failure.jl for the trimmed probe)
        @test !CUDA.attempt_release(CUDA.ReleaseAction(cleanup!,failed,nothing,true))
    end
    failed = nothing
    GC.gc(true)
    @test weak.value !== nothing
    @test calls == [15]
    CUDA.release_held!(reclaim=true)
    @test calls == [15]
end

# a sealed image only reclaims CUDACore's own kinds; other reclaimables are rejected
GPUCompiler.RUNTIME_CODEGEN && @testset "reclaim registry" begin
    empty!(calls)
    r = MockReclaimable()
    CUDA.register_reclaimable!(r)
    CUDA.register_reclaimable!(r)
    CUDA.foreach_reclaimable(CUDA.drop!)
    @test calls == [80]
    # Purge only the mock: no real CUDA resources are needed for this test.
    CUDA.foreach_reclaimable(x -> x isa MockReclaimable && CUDA.purge!(x))
    @test calls == [80,81]
end

@testset "GPUArrays callback reference counting" begin
    freed = Int[]
    ref = GPUArrays.DataRef(x -> push!(freed,x), 42)
    @test isconcretetype(typeof(ref))
    @test isconcretetype(typeof(ref.rc))
    alias = copy(ref)
    @test alias.rc === ref.rc
    GPUArrays.unsafe_free!(ref)
    @test isempty(freed)
    GPUArrays.unsafe_free!(ref)
    @test isempty(freed)
    GPUArrays.unsafe_free!(alias)
    @test freed == [42]
    @test_throws ArgumentError copy(alias)
    freed = Int[]
    ref = GPUArrays.DataRef(x -> push!(freed,x), 43)
    aliases = [copy(ref) for _ in 1:64]
    GPUArrays.unsafe_free!(ref)
    @sync for alias in aliases
        Threads.@spawn GPUArrays.unsafe_free!(alias)
    end
    @test freed == [43]
end
@testset "typed handle cache cleanup" begin
    empty!(calls)
    @test fieldtype(typeof(handle_cache), :ctor) === typeof(create_handle)
    @test fieldtype(typeof(handle_cache), :dtor) === typeof(destroy_handle)
    handle_cache.idle_handles[2] = [102,103]
    CUDA.purge!(handle_cache)
    @test calls == [102,103]
    empty!(calls)
    push!(handle_cache.active_handles, 2=>104)
    @noinline function install_handle_finalizer()
        r = MockResource(90)
        finalizer(_ -> push!(handle_cache,2,104), r)
        WeakRef(r)
    end
    weak = install_handle_finalizer()
    GC.gc(true)
    @test weak.value === nothing
    @test (2=>104) in handle_cache.active_handles
    @test isempty(handle_cache.idle_handles)
    @test CUDA.drain_retired() == 1
    @test isempty(handle_cache.active_handles)
    @test handle_cache.idle_handles[2] == [104]
    CUDA.purge!(handle_cache)
    @test calls == [104]
end

@testset "managed lease callback and last-lease race" begin
    m = fresh_managed()
    CUDA.lease!(m)
    CUDA.release(CUDA.discard,m)
    @test m.mem.freed[] == 0
    @test (Base.@atomic m.pending) === CUDA.discard
    CUDA.unlease!(m)
    @test m.mem.freed[] == 1
    @test (Base.@atomic m.pending) === nothing
    if !GPUCompiler.RUNTIME_CODEGEN
        @test_throws ArgumentError CUDA.release(identity,fresh_managed())
    end
    for _ in 1:250
        m = fresh_managed()
        CUDA.lease!(m)
        @sync begin
            Threads.@spawn CUDA.release(CUDA.discard,m)
            Threads.@spawn CUDA.unlease!(m)
        end
        @test m.mem.freed[] == 1
        @test (Base.@atomic m.pending) === nothing
    end
end
if !GPUCompiler.RUNTIME_CODEGEN
    @testset "unenrolled array construction owns no leaked storage" begin
        managed = fresh_managed()
        ref = CUDA.storage_ref(CUDA.pool_free,managed)
        @test_throws ArgumentError CUDA.CuArray{Float32,1}(ref,(1,))
        @test ref.freed
        @test managed.mem.freed[] == 1
        managed = fresh_managed()
        ref = CUDA.storage_ref(CUDA.pool_free,managed)
        ref.cached = true
        @test_throws ArgumentError CUDA.CuArray{Float32,1}(ref,(1,))
        @test !ref.freed
        @test managed.mem.freed[] == 0
        ref.cached = false
        GPUArrays.unsafe_free!(ref)
        @test managed.mem.freed[] == 1
    end
end
println("CPU lifecycle tests passed; runtime_codegen=", GPUCompiler.RUNTIME_CODEGEN)
