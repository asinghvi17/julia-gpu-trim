using Test
include(joinpath(@__DIR__, "..", "app", "trim-audit.jl"))
verify(io, data, onlywarn=false) =
    Base.invokelatest(Core.Compiler.verify_typeinf_trim, io, data, onlywarn)
clean = IOBuffer()
verify(clean, Any[])
@test String(take!(clean)) == "Trim verify finished with 0 errors, 0 warnings.\n"
# An unresolved C entrypoint supplies a real verifier error (not a mocked verdict).
invalid = Any[Core.svec(Cint, Tuple{typeof(identity), Int})]
for onlywarn in (false, true)
    io = IOBuffer()
    if onlywarn
        verify(io, invalid, true)
    else
        @test_throws Core.TrimFailure verify(io, invalid)
    end
    output = String(take!(io))
    @test occursin("1 error, 0 warnings", output)
    @test !occursin("0 errors, 0 warnings", output)
end
println("S8 verifier audit: explicit clean summary, real error counts and fatal propagation PASS")
