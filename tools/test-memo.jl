using Test, GPUToolbox
# Run the package's existing memoization tests verbatim, including concurrent growth
# and the separate-process serialization check; skip unrelated APIs and IOCapture.
ast = Meta.parseall(read(joinpath(pkgdir(GPUToolbox), "test", "runtests.jl"), String))
labels = Set(["LazyInitialized", "LazyInitialized concurrency", "@memoize",
              "@memoize concurrency", "Session-safe caches"])
function run_selected(ex)
    ex isa Expr || return
    if ex.head === :macrocall && ex.args[1] === Symbol("@testset") &&
            ex.args[3] isa String && ex.args[3] in labels
        Core.eval(Main, ex)
    else
        foreach(run_selected, ex.args)
    end
end
run_selected(ast)
