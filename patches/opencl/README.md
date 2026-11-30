# OpenCL / POCL AOT patches

Apply CUT-01,02,03,06 unchanged to GPUCompiler 2.25.0, GPUArrays 12.3.0,
GPUToolbox 3.7.0 and KernelAbstractions 0.10.9, respectively. Then apply each
package's OCL patches in numeric order:

| Patch | Release | Purpose |
| --- | --- | --- |
| OCL-01 | OpenCL 1.0.0 | Exact signature/options registry, SPIR-V validation, context-bound IL loading, typed cache miss and KA enrollment helper |
| OCL-02 | OpenCL 1.0.0 | Concrete host launch, storage, exception, wait and diagnostic paths; real SVM exception mailbox |
| OCL-03 | OpenCL_jll 2024.10.24+1 | Constant typed driver registry, cleared by the real initializer |
| OCL-04 | LazyJLLWrappers 1.2.7 | Opt-in `lazy_libraries=false` using its existing eager library initialization |

No additional GPUCompiler or KA patch is needed. Default JIT retains runtime
compilation and untyped finalizer storage. The new eager-loader preference is
scoped to the separate POCL AOT environments; its default remains lazy.

Phase 1 accepts a 64-bit POCL CPU, a single-device context, SPIR-V IL and a
fine-grained SVM exception mailbox. The application uses coarse-grained SVM
arrays. The IL, not process-local handles, is serialized into the executable.
POCL's native IL compilation is expected; runtime Julia kernel compilation is
forbidden. Collectives, RNG and relocatable native library packaging remain
outside the sealed phase-1 contract.

See [design](../../docs/POCL-AOT-design.md),
[measurements](../../docs/POCL-AOT-report.md) and
[reproduction](../../app/pocl-aot/README.md). `STATS.json` counts changed lines,
excluding patch headers and context.
