# Build-only evidence for Julia 1.13: its verifier prints no summary for a clean graph.
# Invoke the original verifier once, preserve all diagnostics and fatal errors, and
# acknowledge zero diagnostics only after it actually returned with an empty log.
# JuliaC records its verifier world after loading the application, so this hook is seen.
let original_world = Base.get_world_counter()
    @eval Core.Compiler function verify_typeinf_trim(io::IO, codeinfos::Vector{Any}, onlywarn::Bool)
        buffer = Base.IOBuffer()
        output = ""
        try
            Base.invoke_in_world($original_world, verify_typeinf_trim, buffer, codeinfos, onlywarn)
        finally
            output = String(Base.take!(buffer))
            Base.write(io, output)
            Base.flush(io)
        end
        isempty(output) && Base.println(io, "Trim verify finished with 0 errors, 0 warnings.")
        # Object-generation exit can bypass normal buffered stream shutdown.
        Base.flush(io)
        nothing
    end
end
