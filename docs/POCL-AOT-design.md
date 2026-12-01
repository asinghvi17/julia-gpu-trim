# POCL AOT, phase 1

The target is KA's OpenCL.jl backend on a POCL CPU, with an enrolled Float32
saxpy. This is distinct from KA 0.10's standalone `CPU()`/`POCLBackend`, used by
the existing 445-error / 4-warning probe. Both ultimately consume SPIR-V, but
their host integrations and native ABIs differ. The old probe remains intact.

## Release and existing launch path

The [latest release](https://github.com/JuliaGPU/OpenCL.jl/releases) checked for
this work is OpenCL 1.0.0. Source locations below refer to that release.

KA's `src/backend_launch.jl` constructs `CompilerMetadata`, converts arguments
through KernelInterface, and calls `KI.kernel_function`. OpenCL's
`src/OpenCLKernels.jl:186` activates the backend and calls `clfunction` with the
converted callable and exact device argument tuple. `@Const` conversion lives
in `ext/KernelAbstractionsExt.jl`; its argument is a const device array, not the
host `CLArray`.

`src/compiler/execution.jl` looks up GPUCompiler's integrated cache using
callable type, tuple type, context, device, program backend and compiler options.
`src/compiler/compilation.jl` builds a `SPIRVCompilerTarget` plus
`OpenCLCompilerParams`, runs GPUCompiler inference/LLVM lowering, and emits
SPIR-V. `compile_to_obj` also records the entry name and RNG requirement.
`link_kernel` chooses SPIR-V IL or an OpenCL C translation fallback. The IL path
uses `cl.Program(il=...)`, which calls `clCreateProgramWithIL`, then
`cl.build!`/`clBuildProgram` and `cl.Kernel`/`clCreateKernel`.

The returned `HostKernel` preserves its source callable. Generated
`launch_tuple` converts arguments again, removes ghost arguments, locks managed
allocations, migrates queue ownership and launches through the exception
mailbox. Device arrays carry raw cross-workgroup pointers; OpenCL memory
objects and managed allocations must remain alive through enqueue and completion.

## Sealed hook and enrollment

OCL-01 adds an early branch in `clfunction`, before device/context discovery,
compiler configuration or `methodinstance`. When
`GPUCompiler.RUNTIME_CODEGEN == false`, it calls a method-based registry:

```
aot_image(::Type{F}, ::Type{TT}, canonical_options)::AOTImage
```

Options are a NamedTuple sorted by field name. Enrollment compares values as
well as types; absent or extra options remain distinct. The KA enrollment helper
includes the `name=nothing` option supplied by `KI.kernel_function` and reuses
KA's ordinary checked, non-collective argument preparation. The initial fixture
enrolls `NDLaunch{Int32}`, workgroups of 64 and a dynamic 513-element range.
The signature includes `DynamicCheck` or `NoDynamicCheck`, selected by
`ndrange % workgroupsize`. A 512-element launch therefore needs a separate
entry from the enrolled 513-element launch, even with the same array types.
Other signatures, callable types or options throw `OpenCL.AOTCacheMiss` before
touching a device. There is no compiler fallback. CUT's registry is currently
backend code in CUDACore/AMDGPU, rather than a common GPUCompiler API; this patch
uses the same contract without claiming a nonexistent shared implementation.

Capture runs in the JIT environment. It saves validated SPIR-V, the emitted
entry, SHA-256, exact signature/options, compiler profile and version metadata.
Registration reads and validates these while building the executable, so the
binary contains the bytes and needs no runtime fixture files. The constructor
checks the SPIR-V header/instruction framing and enrolled Kernel entry. Capture
also uses GPUCompiler's SPIR-V validator. Registration asserts the captured
Julia and compiler-package versions, rejecting stale fixtures after upgrades.
The image records `device_rng`; both capture and the image constructor reject
RNG kernels because phase 1 does not support their hidden-state ABI.

## OpenCL-specific runtime boundary

`AOTImage` holds IL, entry, compiler versions, RNG ABI and device profile, plus a
`OncePerProcess` handle cache. Each entry is `(cl.Context, cl.Kernel)`; kernel
handles retain their native program. Context identity is checked on lookup.
No context, program or kernel handle from capture is serialized. A lock protects
first loading; generating an image never publishes handles.

The initial loader accepts only POCL CPU devices with 64-bit addressing, IL
support and the captured compiler profile, in single-device contexts. The
profile records the actual config's `FeatureSet`, fp16/fp64 support, atomics,
subgroup size and SPIR-V driver. Device feature and atomics sets must contain
the captured sets; fp support and subgroup size are checked separately. This
conservative policy covers `has_feature` branches folded out of the module.
The loader queries `CL_DEVICE_IL_VERSION` for the module's SPIR-V version;
`cl_khr_il_program` alone does not guarantee SPIR-V 1.4. Checks and build-log
queries use the sole context device. The loader rejects explicit OpenCL C
translation, including when handles are cached. It
calls the existing IL program constructor, `clBuildProgram` and `clCreateKernel`,
then wraps the native kernel with the existing finalizer and returns an ordinary
`HostKernel` with no RNG requirement. A typed build-log query preserves native
failure details without the generic recursive program-property multiplexer. Argument
conversion, exception mailboxes, queue ownership and launch remain OpenCL's
normal implementation. POCL may compile IL to native CPU instructions at runtime;
the promise is zero runtime **Julia/GPUCompiler kernel compilation**.

The app explicitly selects a POCL CPU and uses coarse-grained SVM `CLArray`
storage. A real fine-grained SVM mailbox retains device exception reporting;
sealed mailbox allocation rejects devices without that capability. It checks
partial workgroups, copies results back, and releases both arrays. Native
initialization and errors stay reachable: no active POCL or
OpenCL initializer is replaced with a stub.

## Reused CUT components and next boundary

* CUT-01 is unchanged: compile-time `runtime_codegen` and suppression of runtime
  compiler initialization/REPL loading in sealed images.
* CUT-02 is unchanged: optional concrete `DataRef` finalizer type, preserving
  JIT's `DataRef{D,Any}`. OpenCL must opt into concrete callbacks where needed.
* CUT-03 is unchanged: specialized memoization constructors and opt-in static
  cooperative waits. OpenCL must select static callbacks for its sealed waits.
* CUT-06 is unchanged: finite KA launch modes and specialized tuning hooks.

OCL-02 specializes the reachable host graph: typed `DataRef` finalizers, finite
managed allocation dispatch, typed event pointers, exception buffers and mailbox
access, static cooperative waits, concrete feature predicates and diagnostics.
Native API wrappers use one bounded retry loop in both JIT and sealed modes,
avoiding the recursive inference cycle through `check` and finalizers. The
low-level wrapper macro has no dependency on GPUCompiler. Only sealed context
diagnostics use `Core.stderr`; JIT diagnostics retain redirected `stderr`.

OCL-03 gives OpenCL_jll a constant, typed driver vector that its initializer
clears before driver registration. OCL-04 adds an opt-in `lazy_libraries=false`
preference to LazyJLLWrappers 1.2.7, choosing its existing fully eager path.
This avoids Julia's dynamically typed `LazyLibrary.path` and callback fields;
actual library loading, callbacks and transitive dependencies still run. Its
default remains lazy. Local deployment uses the shared depot's installed artifacts;
relocatable native dependency deployment is phase 2.

The legacy lane keeps its existing pins and 445/4 ratchet. The separate AOT lane
requires both 0/0 and successful binary execution.
