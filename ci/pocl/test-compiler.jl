# Evaluate selected upstream testsets verbatim, with their original source locations.
# This avoids installing CUDA/AMDGPU test-only targets or running hardware suites.
using Test, GPUCompiler, LLVM, LLVM.IR, LLVM.Build, LLVM.Passes, LLVM.ORC
using SPIRV_LLVM_Backend_jll, SPIRV_LLVM_Translator_jll, SPIRV_Tools_jll
using FileCheck
using ScopedValues: with
import InteractiveUtils
@assert GPUCompiler.RUNTIME_CODEGEN
const upstream = joinpath(pkgdir(GPUCompiler), "test")
include(joinpath(upstream, "helpers", "runtime.jl"))
include(joinpath(upstream, "helpers", "native.jl"))
include(joinpath(upstream, "helpers", "spirv.jl"))
include(joinpath(upstream, "helpers", "test.jl"))

function selected_testsets(path, labels)
    found = Dict{String,Expr}()
    function visit(ex)
        ex isa Expr || return
        if ex.head == :macrocall && ex.args[1] == Symbol("@testset") && ex.args[3] isa String && ex.args[3] in labels
            @assert !haskey(found, ex.args[3]) "ambiguous upstream testset"
            found[ex.args[3]] = ex
        else
            foreach(visit, ex.args)
        end
    end
    visit(Meta.parseall(read(path, String); filename=path))
    @assert Set(keys(found)) == Set(labels) "upstream testsets changed"
    return found
end

native = ["reflection", "compile do-block", "compile hook", "compile hook and cached kernels",
          "method instances for type-valued callees and arguments", "kernels may recurse",
          "unbound typevars", "range check elimination", "always_inline", "overrides",
          "invalid LLVM IR", "unknown intrinsics", "stack allocation intrinsic"]
const native_tests = selected_testsets(joinpath(upstream, "native.jl"), native)
for label in native
    Core.eval(Main, native_tests[label])
end
spirv = ["calling convention", "byval workaround", "byval bug", "kernel state",
         "exception strings", "unsupported type detection", "fma", "nested insertvalue",
         "trap removal", "SPIR-V tools", "reproducible output", "local memory padding"]
const spirv_tests = selected_testsets(joinpath(upstream, "spirv.jl"), spirv)
for target in (:khronos, :llvm)
    global backend = target
    @testset "upstream SPIR-V $target" begin
        for label in spirv
            Core.eval(Main, spirv_tests[label])
        end
    end
end
