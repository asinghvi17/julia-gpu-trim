# Distributed is a transitive SciML dependency. Preserve its GC-message task and
# failure state, using the static error renderer in this sealed application.
# This is the same wait/flush loop as Julia 1.13's Distributed/remotecall.jl.
# No Base monitor, logger, initializer or distributed task is disabled.
@assert !CC.GPUCompiler.RUNTIME_CODEGEN
let D = DiffEqGPU.Distributed
    @eval D function start_gc_msgs_task()
        @async begin
            try
                while true
                    lock(any_gc_flag) do
                        wait(any_gc_flag)
                    end
                    invokelatest(flush_gc_msgs)
                end
            catch err
                Base.showerror_nostdio((err, catch_backtrace()), "Distributed GC message task failed")
                rethrow()
            end
        end
    end
end
