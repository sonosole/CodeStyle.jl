# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   对外接口：仓库 / 文件夹 / 文件 / 函数 四级，全部带 correct
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  四级只在「命中的行区间」上不同：仓库与文件夹是全部行，
#  文件是整文件，函数是那个定义（含 docstring）的行区间，
#  所以 correct=true 时也只改落在区间里的那些行
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const MAXROUND = 6
const SKIPDIR  = Set{String}([".git", ".github", "tmp", "node_modules", "build", "dist", ".julia"])


function filterhits(hits::Vector{Violation}, spans::SpanSpec)
    isnothing(spans) && return hits
    return [v for v ∈ hits if any(sp -> sp[1] ≤ v.line ≤ sp[2], spans)]
end


#= 逐条规则跑一遍文件；correct 时按规则顺序改完再复扫，直到这条规则不再报 =#
function scanfile(file::String,
                  text::String,
                  rls::Vector{Rule},
                  spans::SpanSpec,
                  correct::Bool;
                  mask::Bool = true)
    out  = Violation[]
    nfix = 0
    for r ∈ rls
        hits = filterhits(r.run(parsesrc(file, text; mask = mask)), spans)
        if correct && r.fixable
            for _ ∈ 1:MAXROUND
                fx = [v for v ∈ hits if !isnothing(v.fix)]
                isempty(fx) && break
                text, n = applyfixes(text, fx)
                n == 0 && break
                nfix += n
                hits = filterhits(r.run(parsesrc(file, text; mask = mask)), spans)
            end
        end
        append!(out, hits)
    end
    return text, out, nfix
end


function checkfile(file::AbstractString;
                   correct::Bool = false,
                   only::OnlySpec = nothing,
                   skip::Vector{Symbol} = Symbol[],
                   quiet::Bool = false,
                   spans::SpanSpec = nothing)
    path = String(file)
    isfile(path) || throw(ArgumentError("找不到文件：$path"))
    text = read(path, String)
    text2, out, nfix = scanfile(path, text, selectrules(only, skip), spans, correct)
    text2 == text || write(path, text2)
    report(out, nfix; file = path, quiet = quiet)
    return out
end


function checkfunction(file::AbstractString,
                       name::AbstractString;
                       correct::Bool = false,
                       only::OnlySpec = nothing,
                       skip::Vector{Symbol} = Symbol[],
                       quiet::Bool = false)
    path = String(file)
    isfile(path) || throw(ArgumentError("找不到文件：$path"))
    defs = filter(d -> d.name == String(name), finddefs(readsrc(path)))
    isempty(defs) && throw(ArgumentError("在 $path 里找不到函数 $name"))
    spans = [(d.start, d.stop) for d ∈ defs]
    return checkfile(path; correct = correct, only = only, skip = skip,
                     quiet = quiet, spans = spans)
end


function walkpaths(root::AbstractString, ext::String)
    out = String[]
    for (dir, dirs, files) ∈ walkdir(String(root))
        filter!(d -> !(d ∈ SKIPDIR), dirs)
        for f ∈ files
            endswith(f, ext) && push!(out, joinpath(dir, f))
        end
    end
    sort!(out)
    return out
end


function checkdir(dir::AbstractString;
                  correct::Bool = false,
                  only::OnlySpec = nothing,
                  skip::Vector{Symbol} = Symbol[],
                  quiet::Bool = false)
    isdir(dir) || throw(ArgumentError("找不到文件夹：$dir"))
    out = Violation[]
    for f ∈ walkpaths(dir, ".jl")
        append!(out, checkfile(f; correct = correct, only = only, skip = skip, quiet = quiet))
    end
    quiet || summarize(out)
    return out
end


#= 一边走一边按扩展名分派：.jl 走代码规则，.md 走公式规则 =#
function checkall(root::AbstractString;
                  correct::Bool = false,
                  only::OnlySpec = nothing,
                  skip::Vector{Symbol} = Symbol[],
                  quiet::Bool = false)
    isdir(root) || throw(ArgumentError("找不到文件夹：$root"))
    out = Violation[]
    for f ∈ walkpaths(root, ".jl")
        append!(out, checkfile(f; correct = correct, only = only, skip = skip, quiet = quiet))
    end
    for f ∈ walkpaths(root, ".md")
        append!(out, checkdoc(f; correct = correct, only = only, skip = skip, quiet = quiet))
    end
    quiet || summarize(out)
    return out
end


function checkdoc(file::AbstractString;
                  correct::Bool = false,
                  only::OnlySpec = nothing,
                  skip::Vector{Symbol} = Symbol[],
                  quiet::Bool = false)
    path = String(file)
    isfile(path) || throw(ArgumentError("找不到文件：$path"))
    text = read(path, String)
    text2, out, nfix = scanfile(path, text, pick(MDRULES, only, skip), nothing, correct;
                                mask = false)
    text2 == text || write(path, text2)
    report(out, nfix; file = path, quiet = quiet)
    return out
end


function check(target::AbstractString;
               correct::Bool = false,
               only::OnlySpec = nothing,
               skip::Vector{Symbol} = Symbol[],
               quiet::Bool = false)
    isdir(target) && return checkall(target; correct = correct, only = only,
                                     skip = skip, quiet = quiet)
    isfile(target) || throw(ArgumentError("既不是文件也不是文件夹：$target"))
    endswith(target, ".md") && return checkdoc(target; correct = correct, only = only,
                                                skip = skip, quiet = quiet)
    return checkfile(target; correct = correct, only = only, skip = skip, quiet = quiet)
end


function summarize(vs::Vector{Violation})
    nerr = count(v -> issev(v.rule, :error), vs)
    nwrn = count(v -> issev(v.rule, :warn), vs)
    ninf = length(vs) - nerr - nwrn
    sumbox(stdout, length(vs), nerr, nwrn, ninf)
    return nothing
end


function issev(id::Symbol, sev::Symbol)
    r = ruleof(id)
    return r !== nothing && r.sev === sev
end


function main(args::Vector{String})
    correct = any(a -> a == "--correct", args)
    rest    = filter(a -> !startswith(a, "--"), args)
    isempty(rest) && (println("用法：julia -m CodeStyle <路径> [--correct]"); return nothing)
    check(rest[1]; correct = correct)
    return nothing
end
