# Shared components and AMD-specific boundaries

Validation and retained hunks are reported in REPORT.md and ../../patches/amdgpu/STATS.json.

- GPUCompiler's compile-time `runtime_codegen` preference is CUT-01 unchanged.
  Both backends need to avoid runtime LLVM target/ORC initialization and REPL loading.
  This policy belongs in GPUCompiler, with an explicitly supported sealed mode.
- GPUArrays' optional finalizer type parameter is CUT-02 unchanged. The default
  constructor still produces `DataRef{D,Any}`; the backend chooses a concrete
  callback type only in sealed mode. This is a shared storage ABI mechanism.
- GPUToolbox's constructor specialization, memoization closure consolidation, and
  opt-in static C wait adapter are CUT-03 unchanged. HIP should select the same
  `static=Val(true)` adapter that CUDA uses, preserving the default caller-world
  behavior for JIT programs.
- KernelAbstractions' finite launch-mode dispatch and specialized tuning hook are
  CUT-06 unchanged. They live in the generic launch path used by ROCBackend too.
- An exact callable/argument/options registry and canonical option handling could
  move into GPUCompiler. Image validation and loading stay backend-specific:
  ELF AMDGPU target flags, gfx1200 code objects and HIP modules differ from CUDA
  cubins, SM compatibility and CUDA contexts. Offline capture must reject or
  explicitly retain relocations, hostcalls and exception metadata.
- A typed retirement queue per build-time-enrolled resource kind was implemented
  and then removed by ablation. AMDGPU already has concrete stream/module
  finalizers and stream-ordered buffer frees. With a typed `DataRef` callback and
  specialized context helpers, those existing paths verify and run correctly.
  An extra queue was unnecessary and complicated shutdown. This differs from
  CUDA's `Any`-valued retirement graph, which required a finite dispatcher and an
  inference-cycle workaround. No such dispatcher or `@nospecialize` workaround is
  needed in the minimized AMD patch. A shared lifecycle layer should therefore
  expose typed release operations without forcing both backends into one queue.
- `Base.OncePerProcess` is the shared primitive for process-local lazy state.
  Serialized code images must contain offline bytes and registration descriptions,
  never handles captured from the build process.
- A compile-time HIP library provider policy is AMD-specific. ROCm_Runtime selects
  a whole user-space ROCm distribution, whereas CUDA_Driver_jll selects the
  driver/compat provider. A deployment policy should be fixed at build time and
  must avoid runtime artifact selection and library discovery in a sealed image.
- App-side JLL init stubs are deployment scaffolding, as in the CUDA set. LLVM's
  own unused initializer is stubbed too; the empty-depot test exposed LLVMExtra's
  otherwise remaining artifact lookup. Only
  components outside the enrolled application's runtime dependency graph may be
  stubbed; the active HIP library and its transitive native dependencies remain
  required.
