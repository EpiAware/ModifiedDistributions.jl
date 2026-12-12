# AD backend comparison

What each AD backend costs on ModifiedDistributions.jl's shared AD scenario set. A decision between backends can then be made from numbers rather than the general pattern alone.

Which backends are supported is the per-backend badge row in the [README](https://github.com/EpiAware/ModifiedDistributions.jl#readme). It reports each backend's CI status and its coverage flag from the gradient suite.

## Packages used
Show setup code

```julia
using ModifiedDistributions
using ADFixtures
import DifferentiationInterfaceTest as DIT
# DIT 0.11 dropped its Chairmarks dependency; `benchmark_differentiation`
# needs it loaded explicitly to resolve `run_benchmark!`.
using Chairmarks
using DataFramesMeta
using Statistics
using CairoMakie
using AlgebraOfGraphics
# Reads the published benchmark results when this build has them.
# Imported qualified rather than `using`: the kit exports a large
# test/scaffold surface this page has no use for.
import EpiAwarePackageTools

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)

# A DataFrame is `showable` as `text/html`, and both Literate and
# DocumenterVitepress take that branch first — so returning one from a cell
# drops DataFrames' own styled `<table>` (inline styles, a `Row` index
# column, a column-type row, an `N×M DataFrame` caption) straight into the
# page as raw HTML, outside VitePress's table styling. Wrapping the text in
# a type that is showable ONLY as `text/markdown` makes both writers emit a
# plain pipe table instead, which VitePress renders as a native table.
struct MarkdownOutput
    text::String
end
Base.show(io::IO, ::MIME"text/markdown", t::MarkdownOutput) = print(io, t.text)

# Render `df` as a markdown pipe table: first column left-aligned (the
# label), the rest right-aligned (the numbers). A `|` inside a cell would
# otherwise split it into two columns, so escape it -- registry backend
# names are free text.
_cell(x) = replace(string(x), "|" => "\\|")

function markdown_table(df)
    cols = string.(names(df))
    io = IOBuffer()
    println(io, "| ", join(_cell.(cols), " | "), " |")
    println(io, "|:---|", repeat("---:|", max(length(cols) - 1, 0)))
    for row in eachrow(df)
        println(io, "| ", join((_cell(row[c]) for c in cols), " | "), " |")
    end
    return MarkdownOutput(String(take!(io)))
end

backend_entries = ADFixtures.backends()
scenario_list = ADFixtures.scenarios()

# The registry's optional bookkeeping accessors (see the ADRegistry
# contract): a missing accessor means no broken or skipped scenarios.
function _optional(name, default)
    return isdefined(ADFixtures, name) ? getfield(ADFixtures, name)() : default
end
global_broken = Set(String.(_optional(:broken_scenario_names, String[])))
backend_broken = _optional(
    :backend_broken_scenarios, Dict{String, Set{String}}()
)
backend_skip = _optional(
    :backend_skip_scenarios, Dict{String, Set{String}}()
);
```

## Benchmark

`DifferentiationInterfaceTest.benchmark_differentiation` measures every (backend, scenario) pair the registry supports. Where the package's benchmark suite already measures those pairs, this page renders that run's published results. Otherwise it measures them itself while the docs build runs. Combinations declared broken or skipped in the registry are excluded from their backend's rows. They show up as reduced scenario coverage in the `Scenarios` column below, rather than as timings of gradients that are wrong or crash. The figures are the prepared per-call cost. Each is the fastest of the recorded samples, whether this build measured it or read it from the benchmark run. DifferentiationInterface prepares each backend once, recording a tape for ReverseDiff and compiling a rule for Enzyme and Mooncake. We time the reused operator, so that one-off preparation is excluded. This matches repeated use such as an MCMC run, where preparation is amortised over many gradient calls. Each backend's time and allocations are then divided by the baseline backend's value on the same scenario. The baseline (ForwardDiff wherever the registry has it) sits at 1.0 by construction. Values below 1.0 are faster (or lighter), and values above 1.0 are slower (or heavier). Timings use short per-measurement budgets so the page stays cheap to build. Treat small differences as indicative rather than exact.
Show benchmark code

```julia
# Where the numbers come from. The docs build sets `AD_BENCHMARK_RESULTS`
# from the package-owned const of that name in `docs/docs_config.jl`, and CI
# may set it directly. Unset, the page measures live below. Set, the page
# reads the benchmark run's published results and never measures live:
# falling back would mean running the whole AD grid in this one process, the
# cost reusing those numbers avoids.
results_path = get(ENV, "AD_BENCHMARK_RESULTS", "")
published = if isempty(results_path)
    nothing
else
    EpiAwarePackageTools.load_ad_benchmarks(
        results_path, [e.name for e in backend_entries];
        scenarios = [s.name for s in scenario_list]
    )
end

# Measure every (backend, scenario) pair here, one backend at a time.
function measure_backends()
    parts = map(backend_entries) do entry
        excluded = union(
            global_broken,
            get(backend_broken, entry.name, Set{String}()),
            get(backend_skip, entry.name, Set{String}())
        )
        scens = filter(s -> !(s.name in excluded), scenario_list)
        part = DataFrame(
            DIT.benchmark_differentiation(
                [entry.backend], scens;
                logging = false,
                benchmark_test = false,
                benchmark_seconds = 0.5
            )
        )
        # Label rows with the registry's backend name, which distinguishes
        # configurations (e.g. Enzyme forward vs reverse) sharing a package.
        part[!, :backend_label] .= entry.name
        part
    end
    return @chain vcat(parts...) begin
        @rsubset :operator == ^(:gradient)
        @rtransform begin
            :backend = :backend_label
            :scenario = :scenario.name
            :time_us = :time * 1.0e6
            :bytes_kb = :bytes / 1024
        end
        @rsubset isfinite(:time_us) && isfinite(:bytes_kb)
        @select :backend :scenario :time_us :bytes_kb
    end
end

# Both paths land on the same four columns, so everything below is the same
# whichever one ran. The published rows are already keyed by scenario and
# backend and converted to microseconds and kibibytes by the reader.
bench_long = published === nothing ? measure_backends() :
    DataFrame(published.rows)
have_data = nrow(bench_long) > 0

# The baseline every cost is divided by: ForwardDiff (the org standard) when
# it is among the backends with numbers, otherwise the first that has them.
# Chosen from the data rather than the registry so a run missing the
# ForwardDiff numbers still reports the backends it does have, relative to
# one of them, rather than dividing everything by nothing.
function pick_baseline(measured)
    "ForwardDiff" in measured && return "ForwardDiff"
    isempty(measured) && return "ForwardDiff"
    return first(measured)
end
baseline = pick_baseline(unique(bench_long.backend))

function relative_costs(long, baseline)
    ref = @chain long begin
        @rsubset :backend == baseline
        @select :scenario :ref_time = :time_us :ref_bytes = :bytes_kb
    end
    return @chain long begin
        leftjoin(ref, on = :scenario)
        @rsubset !ismissing(:ref_time) && !ismissing(:ref_bytes)
        @rtransform begin
            :rel_time = :time_us / :ref_time
            :rel_bytes = :bytes_kb / :ref_bytes
        end
    end
end

# Guarded rather than run on an empty frame: with no rows there is no column
# for the row-wise transforms to infer types from, and an empty grouping has
# no columns to order by.
rel = if have_data
    relative_costs(bench_long, baseline)
else
    DataFrame(
        backend = String[], scenario = String[], time_us = Float64[],
        bytes_kb = Float64[], rel_time = Float64[], rel_bytes = Float64[]
    )
end;

# Geometric mean over positive values; guards against a zero-allocation
# scenario sending `log` to -Inf.
function geomean(x)
    pos = filter(>(0), x)
    return isempty(pos) ? NaN : exp(mean(log.(pos)))
end

n_total = length(scenario_list)

function summarise(rel, n_total)
    return @chain rel begin
        @by :backend begin
            :rel_time = round(geomean(:rel_time); digits = 2)
            :rel_bytes = round(geomean(:rel_bytes); digits = 2)
            :scenarios = "$(length(:scenario))/$(n_total)"
        end
        @orderby :rel_time
        rename(
            :backend => "Backend",
            :rel_time => "Relative time",
            :rel_bytes => "Relative allocations",
            :scenarios => "Scenarios"
        )
    end
end

# What this build is missing, as prose: empty when it has every backend the
# registry declares, or when it measured them here rather than reading them.
status_note = published === nothing ? "" :
    EpiAwarePackageTools.ad_benchmark_note(published)
# Trailing `;` because this is the last statement of the chunk: without it
# Literate emits the string itself into the page as a stray output block.
no_data_text = "No measurements are available for this build.";
```

```
Test Summary:               | Total   Time
Testing benchmarks          |     0  33.6s
  ADTypes.AutoForwardDiff() |     0  33.6s
Test Summary:               | Total   Time
Testing benchmarks          |     0  25.5s
  ADTypes.AutoReverseDiff() |     0  25.5s
Test Summary:            | Total     Time
Testing benchmarks       |     0  1m31.1s
  ADTypes.AutoMooncake() |     0  1m31.1s
Test Summary:                   | Total     Time
Testing benchmarks              |     0  1m00.8s
  ADTypes.AutoMooncakeForward() |     0  1m00.8s
Test Summary:                                                                                            | Total     Time
Testing benchmarks                                                                                       |     0  1m47.5s
  ADTypes.AutoEnzyme(mode=EnzymeCore.ReverseMode{false, true, false, EnzymeCore.FFIABI, false, false}()) |     0  1m47.5s
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162137 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %20, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162137 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel100.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162137 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162118 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %20, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162118 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel100.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162118 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162099 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %20, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162099 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel100.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_162099 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_161354 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %20, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_161354 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel100.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_161354 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !273, !tbaa !293, !alias.scope !295, !noalias !333, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1157
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164962 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %32, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164962 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel120.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164962 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164943 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %32, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164943 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel120.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164943 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164924 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %32, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164924 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel120.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164924 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164178 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %.unbox = load double, ptr addrspace(11) %32, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164178 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[2]_ptr.unbox" = load double, ptr addrspace(11) %.sroa.sel120.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Float@double}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Warning: range.jl:928:0: in function preprocess_julia_do_quadgk_164178 void (ptr, ptr addrspace(11), ptr, ptr addrspace(11)): Enzyme: Cannot deduce type of load   %"[3]_ptr.unbox" = load i64, ptr addrspace(11) %.sroa.sel.v.sroa.sel, align 8, !dbg !324, !tbaa !339, !alias.scope !341, !noalias !373, assumed {[-1]:Pointer}
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
┌ Error: Exception while generating log record in module LLVM at /home/runner/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│   exception =
│    task switch not allowed from inside staged nor pure functions
│    Stacktrace:
│        [1] try_yieldto(undo::typeof(Base.ensure_rescheduled))
│          @ Base ./task.jl:1158
│        [2] wait()
│          @ Base ./task.jl:1300
│        [3] uv_write_wait(uvw::Ptr{Nothing})
│          @ Base ./stream.jl:1087
│        [4] uv_write
│          @ ./stream.jl:1066 [inlined]
│        [5] unsafe_write(s::Base.PipeEndpoint, p::Ptr{UInt8}, n::UInt64)
│          @ Base ./stream.jl:1157
│        [6] unsafe_write
│          @ ./io.jl:471 [inlined]
│        [7] unsafe_write
│          @ ./io.jl:827 [inlined]
│        [8] write(s::IOContext{Base.PipeEndpoint}, A::Vector{UInt8})
│          @ Base ./io.jl:861
│        [9] macro expansion
│          @ ./lock.jl:376 [inlined]
│       [10] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:194
│       [11] handle_message(logger::Base.CoreLogging.ConsoleLogger, level::Base.CoreLogging.LogLevel, message::Any, _module::Any, group::Any, id::Any, filepath::Any, line::Any)
│          @ Base.CoreLogging ./logging/ConsoleLogger.jl:110
│       [12] #invokelatest_gr#232
│          @ ./reflection.jl:1348 [inlined]
│       [13] invokelatest_gr
│          @ ./reflection.jl:1342 [inlined]
│       [14] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any; kwargs...)
│          @ Base.CoreLogging ./logging/logging.jl:434
│       [15] handle_message_nothrow(logger::Any, level::Any, msg::Any, _module::Any, group::Any, id::Any, file::Any, line::Any)
│          @ Base.CoreLogging ./logging/logging.jl:431
│       [16] macro expansion
│          @ ./logging/logging.jl:419 [inlined]
│       [17] process_diagnostic(state::LLVM.DiagnosticState, diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
│       [18] #handle_diagnostic##0
│          @ ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214 [inlined]
│       [19] library!
│          @ ~/.julia/packages/LLVM/iVrsv/src/library.jl:296 [inlined]
│       [20] handle_diagnostic(diag_ref::Ptr{LLVM.API.LLVMOpaqueDiagnosticInfo}, args::Ptr{Nothing})
│          @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:214
│       [21] EnzymeCreateForwardDiff(logic::Enzyme.Logic, todiff::LLVM.Function, retType::Enzyme.API.CDIFFE_TYPE, constant_args::Vector{Enzyme.API.CDIFFE_TYPE}, TA::Enzyme.TypeAnalysis, returnValue::Bool, mode::Enzyme.API.CDerivativeMode, runtimeActivity::Bool, strongZero::Bool, width::Int64, additionalArg::Ptr{Nothing}, typeInfo::Enzyme.FnTypeInfo, uncacheable_args::Vector{Bool})
│          @ Enzyme.API ~/.julia/packages/Enzyme/5cjcV/src/api.jl:298
│       [22] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3635 [inlined]
│       [23] macro expansion
│          @ ~/.julia/packages/LLVM/iVrsv/src/base.jl:671 [inlined]
│       [24] enzyme!(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, interp::Enzyme.Compiler.Interpreter.EnzymeInterpreter{Nothing}, mod::LLVM.Module, primalf::LLVM.Function, TT::Type, mode::Enzyme.API.CDerivativeMode, width::Int64, parallel::Bool, actualRetType::Type, wrap::Bool, modifiedBetween::NTuple{N, Bool} where N, returnPrimal::Bool, expectedTapeType::Type, loweredArgs::Set{Int64}, boxedArgs::Set{Int64}, removedRoots::Set{Int64}, enzyme_ctx::Enzyme.EnzymeContext)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:3458
│       [25] compile_unhooked_impl(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7151
│       [26] compile_unhooked(output::Symbol, job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:6272
│       [27] (::GPUCompiler.var"#compile##0#compile##1"{Symbol})()
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:92
│       [28] report_failure(f::GPUCompiler.var"#compile##0#compile##1"{Symbol}, job::GPUCompiler.CompilerJob)
│          @ GPUCompiler ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:126
│       [29] compile
│          @ ~/.julia/packages/GPUCompiler/txLDo/src/driver.jl:91 [inlined]
│       [30] _thunk(job::GPUCompiler.CompilerJob{Enzyme.Compiler.EnzymeTarget{GPUCompiler.NativeCompilerTarget}, Enzyme.Compiler.EnzymeCompilerParams{Enzyme.Compiler.PrimalCompilerParams}}, postopt::Bool)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8167
│       [31] _thunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8165 [inlined]
│       [32] cached_compilation
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8259 [inlined]
│       [33] thunkbase(mi::Core.MethodInstance, World::UInt64, FA::Type{<:EnzymeCore.Annotation}, A::Type{<:EnzymeCore.Annotation}, TT::Type, Mode::Enzyme.API.CDerivativeMode, width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, edges::Vector{Any})
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8468
│       [34] thunk_generator(world::UInt64, source::Union{LineNumberNode, Method}, FA::Type, A::Type, TT::Type, Mode::Enzyme.API.CDerivativeMode, Width::Int64, ModifiedBetween::NTuple{N, Bool} where N, ReturnPrimal::Bool, ShadowInit::Bool, ABI::Type, ErrIfFuncWritten::Bool, RuntimeActivity::Bool, StrongZero::Bool, self::Any, fakeworld::Any, fa::Type, a::Type, tt::Type, mode::Type, width::Type, modifiedbetween::Type, returnprimal::Type, shadowinit::Type, abi::Type, erriffuncwritten::Type, runtimeactivity::Type, strongzero::Type)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8614
│       [35] call_get_staged
│          @ ./../usr/share/julia/Compiler/src/utilities.jl:0 [inlined]
│       [36] get_staged(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:88
│       [37] retrieve_code_info(mi::Core.MethodInstance, world::UInt64)
│          @ Compiler ./../usr/share/julia/Compiler/src/utilities.jl:121
│       [38] InferenceState
│          @ ./../usr/share/julia/Compiler/src/inferencestate.jl:603 [inlined]
│       [39] typeinf_edge(interp::Compiler.NativeInterpreter, method::Method, atype::Any, sparams::Core.SimpleVector, caller::Compiler.InferenceState, edgecycle::Bool, edgelimited::Bool)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1197
│       [40] abstract_call_method(interp::Compiler.NativeInterpreter, method::Method, sig::Any, sparams::Core.SimpleVector, hardlimit::Bool, si::Compiler.StmtInfo, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:760
│       [41] (::Compiler.var"#infercalls#abstract_call_gf_by_type##0"{Compiler.ArgInfo, Compiler.StmtInfo, Compiler.CallInferenceState, Compiler.Future{Compiler.CallMeta}, Vector{Compiler.MethodMatchTarget}, Compiler.MethodMatches, Vector{Any}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#tmerge##0#tmerge##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.var"#⊑##0#⊑##1"{Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}}, Compiler.InferenceLattice{Compiler.ConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}, Compiler.InferenceLattice{Compiler.InterConditionalsLattice{Compiler.PartialsLattice{Compiler.ConstsLattice}}}})(interp::Compiler.NativeInterpreter, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:190
│       [42] abstract_call_gf_by_type(interp::Compiler.NativeInterpreter, func::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, atype::Any, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:361
│       [43] abstract_call_known(interp::Compiler.NativeInterpreter, f::Any, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:2971
│       [44] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, si::Compiler.StmtInfo, sv::Compiler.InferenceState, max_methods::Int64)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3077
│       [45] abstract_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3070 [inlined]
│       [46] abstract_call(interp::Compiler.NativeInterpreter, arginfo::Compiler.ArgInfo, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3230
│       [47] abstract_eval_call
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3248 [inlined]
│       [48] abstract_eval_statement_expr(interp::Compiler.NativeInterpreter, e::Expr, sstate::Compiler.StatementState, sv::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3604
│       [49] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3998 [inlined]
│       [50] abstract_eval_basic_statement
│          @ ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:3955 [inlined]
│       [51] typeinf_local(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState, nextresult::Compiler.CurrentState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4504
│       [52] typeinf(interp::Compiler.NativeInterpreter, frame::Compiler.InferenceState)
│          @ Compiler ./../usr/share/julia/Compiler/src/abstractinterpretation.jl:4665
│       [53] typeinf_ext(interp::Compiler.NativeInterpreter, mi::Core.MethodInstance, source_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1501
│       [54] typeinf_ext_toplevel
│          @ ./../usr/share/julia/Compiler/src/typeinfer.jl:1728 [inlined]
│       [55] typeinf_ext_toplevel(mi::Core.MethodInstance, world::UInt64, source_mode::UInt8, trim_mode::UInt8)
│          @ Compiler ./../usr/share/julia/Compiler/src/typeinfer.jl:1737
│       [56] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1188 [inlined]
│       [57] runtime_iterate_fwd(::Type{Val{(false, true, true, true)}}, ::Val{true}, ::Val{false}, ::Val{1}, ::Val{@NamedTuple{var"1", var"2"}}, ::typeof(QuadGK.quadgk), ::Nothing, ::Core.SimpleVector, ::Core.SimpleVector, ::Vector{Float64}, ::Vector{Float64}, ::Core.SimpleVector, ::Core.SimpleVector)
│          @ Enzyme.Compiler ~/.julia/packages/Enzyme/5cjcV/src/rules/jitrules.jl:1224
│       [58] _cumhazard
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:91
│       [59] _numeric_logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/ext/ModifiedDistributionsQuadGKExt.jl:105
│       [60] logpdf
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/src/Modified.jl:880 [inlined]
│       [61] #55
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:218 [inlined]
│       [62] bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1160
│       [63] override_bc_mapreduce
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler/interpreter.jl:1143 [inlined]
│       [64] _mapreduce_dim
│          @ ./reducedim.jl:347 [inlined]
│       [65] mapreduce
│          @ ./reducedim.jl:330 [inlined]
│       [66] _sum
│          @ ./reducedim.jl:1003 [inlined]
│       [67] sum
│          @ ./reducedim.jl:999 [inlined]
│       [68] #53
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:213 [inlined]
│       [69] fwddiffejulia__53_159717_inner_45wrap
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/test/ADFixtures/src/ADFixtures.jl:0
│       [70] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:8093 [inlined]
│       [71] enzyme_call
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7508 [inlined]
│       [72] ForwardModeThunk
│          @ ~/.julia/packages/Enzyme/5cjcV/src/compiler.jl:7406 [inlined]
│       [73] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:782 [inlined]
│       [74] autodiff
│          @ ~/.julia/packages/Enzyme/5cjcV/src/Enzyme.jl:651 [inlined]
│       [75] macro expansion
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:739 [inlined]
│       [76] #gradient#286
│          @ ~/.julia/packages/Enzyme/5cjcV/src/sugar.jl:614 [inlined]
│       [77] value_and_gradient
│          @ ~/.julia/packages/DifferentiationInterface/sdmMR/ext/DifferentiationInterfaceEnzymeExt/forward_onearg.jl:186 [inlined]
│       [78] (::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"})(184::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/Chairmarks/yJzRJ/src/macro_tools.jl:57
│       [79] _benchmark_3(f::DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}, evals::Int64, warmup::Bool, args::DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}})
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:145
│       [80] (::Chairmarks.var"#_benchmark_2##0#_benchmark_2##1"{Nothing, Bool, Int64, Bool, Tuple{DifferentiationInterfaceTestChairmarksExt.var"#307#308"{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Vector{Float64}, ADFixtures.var"#53#54"}}, Tuple{DifferentiationInterfaceEnzymeExt.EnzymeForwardGradientPrep{Tuple{ADFixtures.var"#53#54", ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, Vector{Float64}, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}, 1, Nothing, Tuple{Nothing, Nothing}, Tuple{Tuple{Vector{Float64}}}}}, Base.RefValue{UInt64}, Tuple{Int64}})(i::Int64)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:124
│       [81] ntuple
│          @ ./ntuple.jl:19 [inlined]
│       [82] _benchmark_2(args1::Any, setup::Any, teardown::Any, gc::Bool, evals::Int64, warmup::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:121
│       [83] _benchmark_1(init::Any, setup::Any, teardown::Any, evals::Union{Nothing, Int64}, samples::Union{Nothing, Int64}, seconds::Union{Nothing, Float64}, gc::Bool, fs::Any)
│          @ Chairmarks ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:40
│       [84] #benchmark#7
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:17 [inlined]
│       [85] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:12 [inlined]
│       [86] benchmark
│          @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:5 [inlined]
│     ┌ [87] benchmark
│     │    @ ~/.julia/packages/Chairmarks/yJzRJ/src/benchmarking.jl:4 [inlined]
│     ╰───── repeated 2 times
│       [89] benchmark_aux(ba::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scen::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; subset::Symbol, s::Float64)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:126
│       [90] benchmark_aux
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:123 [inlined]
│       [91] run_benchmark!(data::DifferentiationInterfaceTest.DifferentiationBenchmark{Float64}, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}, scenario::DifferentiationInterfaceTest.Scenario{:gradient, :out, :out, ADFixtures.var"#53#54", Vector{Float64}, Float64, Nothing, Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}, Nothing, Nothing, @NamedTuple{x::Vector{Float64}, contexts::Tuple{DifferentiationInterface.Constant{Distributions.LogNormal{Float64}}, DifferentiationInterface.Constant{Vector{Float64}}}}}; logging::Bool, subset::Symbol, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::Function)
│          @ DifferentiationInterfaceTestChairmarksExt ~/.julia/packages/DifferentiationInterfaceTest/mitFS/ext/DifferentiationInterfaceTestChairmarksExt/benchmark_eval.jl:36
│       [92] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [93] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│       [94] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:194 [inlined]
│       [95] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [96] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:137 [inlined]
│       [97] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│       [98] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:135 [inlined]
│       [99] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:2048 [inlined]
│      [100] macro expansion
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132 [inlined]
│      [101] macro expansion
│          @ /opt/hostedtoolcache/julia/1.13.5/x64/share/julia/stdlib/v1.13/Test/src/Test.jl:1967 [inlined]
│      [102] test_differentiation(backends::Vector{ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}}, scenarios::Vector{DifferentiationInterfaceTest.Scenario{:gradient, :out}}; testset_name::Nothing, correctness::Bool, type_stability::Symbol, allocations::Symbol, benchmark::Symbol, excluded::Vector{Symbol}, detailed::Bool, logging::Bool, isapprox::typeof(isapprox), atol::Int64, rtol::Float64, scenario_intact::Bool, sparsity::Bool, reprepare::Bool, ignored_modules::Nothing, function_filter::DifferentiationInterfaceTest.var"#test_differentiation##4#test_differentiation##5", skip_allocations::Bool, count_calls::Bool, benchmark_test::Bool, benchmark_seconds::Float64, benchmark_aggregation::typeof(minimum), adaptive_batchsize::Bool)
│          @ DifferentiationInterfaceTest ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:132
│      [103] test_differentiation
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:98 [inlined]
│      [104] #benchmark_differentiation#366
│          @ ~/.julia/packages/DifferentiationInterfaceTest/mitFS/src/test_differentiation.jl:248 [inlined]
│      [105] (::Main.var"##142".var"#measure_backends##0#measure_backends##1")(entry::@NamedTuple{name::String, backend::ADTypes.AutoEnzyme{EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}, Nothing}})
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:26
│      [106] iterate
│          @ ./generator.jl:48 [inlined]
│      [107] collect_to!(dest::Vector{DataFrames.DataFrame}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, offs::Int64, st::Int64)
│          @ Base ./array.jl:886
│      [108] collect_to_with_first!
│          @ ./array.jl:864 [inlined]
│      [109] _collect(c::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"}, ::Base.EltypeUnknown, isz::Base.HasShape{1})
│          @ Base ./array.jl:858
│      [110] collect_similar(cont::Vector{NamedTuple{(:name, :backend)}}, itr::Base.Generator{Vector{NamedTuple{(:name, :backend)}}, Main.var"##142".var"#measure_backends##0#measure_backends##1"})
│          @ Base ./array.jl:763
│      [111] map(f::Function, A::Vector{NamedTuple{(:name, :backend)}})
│          @ Base ./abstractarray.jl:3396
│      [112] measure_backends()
│          @ Main.var"##142" ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:19
│      [113] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/src/benchmarks/ad-comparison.md:55
│      [114] eval(m::Module, e::Any)
│          @ Core ./boot.jl:489
│      [115] include_string(mapexpr::typeof(identity), mod::Module, code::String, filename::String)
│          @ Base ./loading.jl:3091
│      [116] include_string
│          @ ./loading.jl:3101 [inlined]
│      [117] #61
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:962 [inlined]
│      [118] task_local_storage(body::Literate.var"#61#62"{String, Bool, Module, String}, key::Symbol, val::String)
│          @ Base ./task.jl:298
│      [119] #59
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:958 [inlined]
│      [120] (::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}})()
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:170
│      [121] with_logstate(f::IOCapture.var"#12#13"{Type{Union{}}, Literate.var"#59#60"{String, Bool, Module, String}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}, IOContext{Base.PipeEndpoint}}, logstate::Base.CoreLogging.LogState)
│          @ Base.CoreLogging ./logging/logging.jl:542
│      [122] with_logger(f::Function, logger::Base.CoreLogging.ConsoleLogger)
│          @ Base.CoreLogging ./logging/logging.jl:653
│      [123] capture(f::Literate.var"#59#60"{String, Bool, Module, String}; rethrow::Type, color::Bool, passthrough::Bool, capture_buffer::IOBuffer, io_context::Vector{Any})
│          @ IOCapture ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:167
│      [124] capture
│          @ ~/.julia/packages/IOCapture/MR051/src/IOCapture.jl:100 [inlined]
│      [125] execute_block(sb::Module, block::String; inputfile::String, fake_source::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:956
│      [126] execute_block
│          @ ~/.julia/packages/Literate/JNQsb/src/Literate.jl:938 [inlined]
│      [127] execute_markdown!(io::IOBuffer, sb::Module, block::String, outputdir::String; inputfile::String, fake_source::String, flavor::Literate.DocumenterFlavor, image_formats::Vector{Tuple{MIME, String}}, file_prefix::String, softscope::Bool, continue_on_error::Bool)
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:683
│      [128] (::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64})()
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:651
│      [129] cd(f::Literate.var"#42#43"{Dict{String, Any}, IOBuffer, Module, Literate.CodeChunk, Int64}, dir::String)
│          @ Base.Filesystem ./file.jl:112
│      [130] markdown(inputfile::String, outputdir::String; config::Dict{Any, Any}, kwargs::@Kwargs{flavor::Literate.DocumenterFlavor, execute::Bool, mdstrings::Bool, credit::Bool})
│          @ Literate ~/.julia/packages/Literate/JNQsb/src/Literate.jl:650
│      [131] top-level scope
│          @ ~/work/ModifiedDistributions.jl/ModifiedDistributions.jl/docs/run_literate_tutorial.jl:18
│      [132] include(mod::Module, _path::String)
│          @ Base ./Base.jl:309
│      [133] exec_options(opts::Base.JLOptions)
│          @ Base ./client.jl:344
│      [134] _start()
│          @ Base ./client.jl:577
└ @ LLVM ~/.julia/packages/LLVM/iVrsv/src/core/context.jl:231
Test Summary:                                                                                     | Total   Time
Testing benchmarks                                                                                |     0  50.0s
  ADTypes.AutoEnzyme(mode=EnzymeCore.ForwardMode{false, EnzymeCore.FFIABI, false, true, false}()) |     0  50.0s

```

```julia
MarkdownOutput(status_note)
```

### Summary

Geometric mean of the relative cost across the scenarios each backend can handle. `Scenarios` reports coverage, since a partial backend averages only over the scenarios it differentiates.

```julia
have_data ? markdown_table(summarise(rel, n_total)) :
    MarkdownOutput(no_data_text)
```

| Backend            | Relative time | Relative allocations | Scenarios |
|:------------------ | -------------:| --------------------:| ---------:|
| Enzyme forward     |          0.81 |                 2.12 |     14/14 |
| ForwardDiff        |           1.0 |                  1.0 |     14/14 |
| Enzyme reverse     |          1.94 |                 1.53 |     13/14 |
| Mooncake reverse   |          2.41 |                 1.02 |     12/14 |
| Mooncake forward   |          5.31 |                 6.16 |     13/14 |
| ReverseDiff (tape) |         42.78 |                85.12 |     14/14 |

### Spread across scenarios

Each box summarises a backend's relative cost across the scenario set. The scale is logarithmic, so speed-ups and slow-downs are symmetric around the baseline at 1.0.
Show plotting code

```julia
function long_plot_frame(rel)
    return @chain rel begin
        stack(
            [:rel_time, :rel_bytes],
            variable_name = :metric, value_name = :value
        )
        @rsubset isfinite(:value) && :value > 0
        @rtransform begin
            :metric = :metric == "rel_time" ? "Relative time" :
                "Relative allocations"
            :family = first(split(:backend))
            :mode = occursin("reverse", lowercase(:backend)) ? "reverse" :
                "forward"
        end
    end
end

plot_df = if have_data
    long_plot_frame(rel)
else
    DataFrame(
        backend = String[], scenario = String[], metric = String[],
        value = Float64[], family = String[], mode = String[]
    )
end

# Facet order: time then allocations. AlgebraOfGraphics draws the facets.
metric_order = ["Relative time", "Relative allocations"]

# With nothing measured the axes are left off entirely and the figure carries
# the reason instead: an empty log-scale box plot has no boxes to draw and
# would read as a rendering fault rather than as missing numbers.
fig_relative = if have_data
    draw(
        data(plot_df) *
            mapping(
            :backend => "",
            :value => "Cost relative to $baseline",
            col = :metric => sorter(metric_order)
        ) *
            visual(BoxPlot);
        figure = (size = (1200, 500),),
        axis = (yscale = log10, xticklabelrotation = pi / 4),
        facet = (; linkyaxes = :none)
    )
else
    fig = Figure(size = (1200, 500))
    Label(fig[1, 1], no_data_text; tellwidth = false)
    fig
end;
```

```julia
fig_relative
```

### Per scenario

The same data with one point per scenario, so individual outliers show rather than being summarised. Scenarios are on the horizontal axis and relative cost is on the vertical axis (log scale). Backends are coloured, and the plot is faceted by metric.
Show plotting code

```julia
# As above, the axes are skipped entirely when nothing was measured.
fig_scenarios = if have_data
    draw(
        data(plot_df) *
            mapping(
            :scenario => "",
            :value => "Cost relative to $baseline",
            color = :family => "Backend family",
            marker = :mode => "Mode",
            col = :metric => sorter(metric_order)
        ) *
            visual(Scatter, markersize = 11);
        figure = (size = (1600, 800),),
        axis = (yscale = log10, xticklabelrotation = pi / 4),
        facet = (; linkyaxes = :none)
    )
else
    fig = Figure(size = (1600, 800))
    Label(fig[1, 1], no_data_text; tellwidth = false)
    fig
end;
```

```julia
fig_scenarios
```

`bench_long` holds the absolute per-scenario timings and allocations behind every relative figure above. `rel` holds the ratios themselves.

## Choosing a backend

The numbers above are this package's scenarios, but the shape of them is general. Forward mode (ForwardDiff, Enzyme forward, Mooncake forward) costs one pass per parameter. It wins when the parameter count is small. Reverse mode (ReverseDiff, Enzyme reverse, Mooncake reverse) costs one pass per output regardless of the parameter count. It pays off once this package's quantities sit inside a larger model with many latent parameters. Turing's [AD guidance](https://turinglang.org/docs/usage/automatic-differentiation/) puts the crossover around 20 parameters.

ForwardDiff is the simplest fast default below that and needs no configuration. Above it, switch to a reverse-mode backend through the sampler's `adtype`. For example, use `sample(model, NUTS(; adtype = AutoMooncake()), 1000)`. The surest choice is to benchmark the backends on your own model.

Where the registry enables Enzyme, the standard configuration defers per-value activity decisions to runtime. It is set as follows.

```julia
using ADTypes, Enzyme
AutoEnzyme(mode = Enzyme.set_runtime_activity(Enzyme.Reverse))
```

Runtime activity is not free. On paths that do not need it, it can make Enzyme several times slower. Where one Enzyme configuration is applied to every scenario, the rows for it above are conservative.

When a backend misbehaves, start with ForwardDiff. It fails with ordinary Julia `MethodError`s that point at the offending call, where Enzyme and Mooncake report at the compiled-IR level. `test/ad/run_selected.jl` checks a single (backend, scenario) pair without running the full suite.

```
julia --project=test/ad test/ad/run_selected.jl --backend enzyme --scenario AR
```

A combination that is genuinely broken is declared in the `ADFixtures` registry. Use `backend_broken_scenarios`, or `backend_skip_scenarios` when it cannot run at all. That excludes it here and marks it `@test_broken` in the gradient tests rather than leaving the suite red.

## Reproducing this page

Every backend on this page is measured in a single run on one machine. The figures compare with each other, but not with another machine's. To regenerate locally, run the following.

```
task docs
```

Or, equivalently, run this.

```
julia --project=docs docs/make.jl
```

The build reads the gradient numbers this package's benchmark run deployed to its `benchmarks` branch, under `history/results/`, whenever it can reach them. Where it cannot, it measures every backend in the docs process. For a large registry that takes as long as the whole AD test matrix run one job after another. Point the build at a results file or directory to read a particular run.

```
AD_BENCHMARK_RESULTS=bench-results julia --project=docs docs/make.jl
```

`docs/docs_config.jl`'s `AD_BENCHMARK_RESULTS` sets the same location for every build. With either set, the page reads those numbers and never measures anything itself. A build whose results are missing or incomplete says so above rather than quietly measuring them again.

## See also
- `test/ad/` holds the gradient tests as tagged `@testitem`s, validated against a ForwardDiff reference with `DifferentiationInterfaceTest.test_differentiation`. Pass a backend tag (e.g. `TAG=enzyme_reverse task test-ad-backend`) to run a single backend, as the per-backend CI does.

- `test/ADFixtures` is the package-owned registry this page renders from. Scenarios, backends, and broken/skip declarations all live there.

- The shared harness and the `ADRegistry` contract live in [EpiAwarePackageTools.jl](https://github.com/EpiAware/EpiAwarePackageTools.jl).
