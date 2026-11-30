using CUDACore, GPUCompiler
const CUDA = CUDACore

# A resource whose cleanup fails: releasing it must be reported exactly once (on stderr),
# and the resource must be kept alive. This needs no GPU, so it also runs on a CPU-only
# host. Exit code 0 means both held; the report is left in the file named by the first
# argument (default: a temporary file).
mutable struct FailingResource
    id::Int
end
CUDA.release_now(::FailingResource) = error("forced release failure")
CUDA.aot_extra_kinds() = (Val(FailingResource),)

const MESSAGE = "Failed to release a GPU resource; keeping it alive"

# capture stderr while `f` runs. (the do-block form of `redirect_stderr` restores an
# abstractly typed stream, which a trimmed image cannot resolve; redirecting to concrete
# `IOStream`s is fine.)
function capturing_stderr(f::F, path::String) where {F}
    saved = fdio(ccall(:dup, Cint, (Cint,), 2))
    io = open(path, "w")
    redirect_stderr(io)
    try
        f()
    finally
        redirect_stderr(saved)
        close(io)
    end
end

function @main(args::Vector{String})::Cint
    path = isempty(args) ? tempname() : args[1]
    CUDA.retire!(FailingResource(1))
    drained = capturing_stderr(path) do
        CUDA.drain_retired()
    end
    drained == 1 || return 1
    text = read(path, String)
    count(MESSAGE, text) == 1 || return 2
    occursin("forced release failure", text) || return 3
    held = Base.@lock CUDA.resource_holds.lock length(CUDA.resource_holds.reclaim)
    held == 1 || return 4
    return 0
end
