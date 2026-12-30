# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   对外接口：仓库 / 文件夹 / 文件 / 函数 四级，全部带 correct
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  四级只在「命中的行区间」上不同：仓库与文件夹是全部行，
#  文件是整文件，函数是那个定义（含 docstring）的行区间，
#  所以 correct=true 时也只改落在区间里的那些行
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    MAXROUND

Hold how many times one rule re-runs after rewriting the file
"""
const MAXROUND = 6
"""
    SKIPDIR

Hold the directory names no walk ever enters
"""
const SKIPDIR  = Set{String}([".git", ".github", "tmp", "node_modules", "build", "dist", ".julia"])


"""
    filterhits(hits::Vector{Violation}, spans::SpanSpec)

Keep only the findings that fall inside the given line ranges
"""
function filterhits(hits::Vector{Violation}, spans::SpanSpec)
    isnothing(spans) && return hits
    return [v for v ∈ hits if any(sp -> sp[1] ≤ v.line ≤ sp[2], spans)]
end


#= 逐条规则跑一遍文件；correct 时按规则顺序改完再复扫，直到这条规则不再报 =#
"""
    scanfile(file::String, text::String, rls::Vector{Rule}, spans::SpanSpec, correct::Bool; mask = true)

Run the rules over one text and return the rewritten text, the findings and the fix count

`correct` 时每条规则改完再复扫，最多 `MAXROUND` 轮，直到这条规则不再报；
整份规则表也整轮重跑到文本不再变为止——后一条规则插了空行、挪了对齐列，
前一条规则就可能又有了活干，只跑一遍会留下「改完还报」。

改之前先把语法树存一份：一条规则改完，若语法树变了就**撤回这次改动**、
报一条 `autofix-guard`，文件保持原样。所以这个库拿去改别人的仓库时，
最坏情况是「没改」而不是「改坏」。

源文件自己就解析不了（缺 `end`、半截文件、比本解释器新的语法）时**整份不动**：
只报一条 `syntax-error` 指到第一处报错行，交给用户自己修。
改一半会让用户回去看时前后风格不一致，比不改更让人困惑。
"""
function scanfile(file::String,
                  text::String,
                  rls::Vector{Rule},
                  spans::SpanSpec,
                  correct::Bool;
                  mask::Bool = true)
    out  = Violation[]
    nfix = 0
    #= 解析不了的文件整份不动，只报位置（fail-closed） =#
    if mask
        bad = synviol(file, text)
        isempty(bad) || return text, bad, 0
    end
    for pass ∈ 1:MAXROUND
        out = Violation[]
        was = text
        for r ∈ rls
            hits = filterhits(r.run(parsesrc(file, text; mask)), spans)
            if correct && r.fixable
                #= 纯排版规则的底线：改完的语法树必须和改之前一模一样 =#
                guard = mask && !(r.id ∈ SEMANTIC)
                base  = nothing
                seen  = false
                for _ ∈ 1:MAXROUND
                    fx = [v for v ∈ hits if !isnothing(v.fix)]
                    isempty(fx) && break
                    new, n = applyfixes(text, fx)
                    n == 0 && break
                    if guard
                        seen || (base = astof(text); seen = true)
                        if !isnothing(base) && !sameast(base, astof(new))
                            #= 一整批里混进了一条会动语义的：退回逐条试，
                            #  坏的那条扔掉、其余照改。整批一起撤会把同一条规则
                            #  在这个文件里的正经活全废掉，外面就看见「改完还报」。 =#
                            keep    = text
                            moved   = 0
                            refused = nothing
                            for v ∈ fx
                                cand, m = applyfixes(keep, [v])
                                m == 0 && continue
                                if sameast(base, astof(cand))
                                    keep  = cand
                                    moved += m
                                elseif isnothing(refused)
                                    refused = v
                                end
                            end
                            text  = keep
                            nfix += moved
                            if !isnothing(refused)
                                push!(out, Violation(GUARD, refused.path, refused.line,
                                                     refused.col,
                                                     "改完语法树会变，$(r.id) 这条改动已撤回",
                                                     nothing, refused.line:(refused.line - 1)))
                            end
                            moved == 0 && break
                            hits = filterhits(r.run(parsesrc(file, text; mask)), spans)
                            break
                        end
                    end
                    text  = new
                    nfix += n
                    hits = filterhits(r.run(parsesrc(file, text; mask)), spans)
                end
            end
            append!(out, hits)
        end
        text == was && break
    end
    return text, out, nfix
end


"""
    checkfile(file::AbstractString; correct::Bool = false, only = nothing,
              skip = Symbol[], quiet = false, sev = :all, spans = nothing)

Check one Julia file and print what breaks the rules

# Arguments
+ `file`：要检查的文件
+ `correct`：`true` 时边报边改，改完再扫一遍直到不再报
+ `only` / `skip`：只跑某几条规则 / 跳过某几条规则
+ `quiet`：`true` 时只返回违规，不打印报告
+ `sev`：只印某一层，`:error` / `:warn` / `:info`，缺省 `:all` 全印
+ `spans`：只认落在这些行区间里的违规，供「只改某个函数」用

# Example
```julia
julia> checkfile("src/fix.jl"; quiet = true)
Violation[]

julia> checkfile("src/fix.jl"; sev = :error)
```

!!! note
    `correct = true` 会把改动直接写回磁盘，写之前不做备份
"""
function checkfile(file::AbstractString;
                   correct::Bool = false,
                   only::OnlySpec = nothing,
                   skip::Vector{Symbol} = Symbol[],
                   quiet::Bool = false,
                   sev::Symbol = :all,
                   spans::SpanSpec = nothing)
    path = String(file)
    isfile(path) || throw(ArgumentError("找不到文件：$path"))
    #= md 走 md 的规则，别把代码规则套到 markdown 上（会拆坏 URL 与链接） =#
    low = lowercase(path)
    (endswith(low, ".md") || endswith(low, ".markdown")) &&
        return checkdoc(path; correct, only, skip, quiet, sev)
    text = read(path, String)
    text2, out, nfix = scanfile(path, text, selectrules(only, skip), spans, correct)
    text2 == text || write(path, text2)
    report(out, nfix; file = path, quiet, sev)
    return out
end


"""
    checkfunction(file::AbstractString, name::AbstractString; correct::Bool = false,
                  only = nothing, skip = Symbol[], quiet = false, sev = :all)

Check one function of a file and leave the rest of that file alone

命中的行区间取那个定义（含 docstring）的起止行，因此 `correct = true` 也只改这一段。

# Example
```julia
julia> checkfunction("src/fix.jl", "applyfixes"; quiet = true)
Violation[]
```
"""
function checkfunction(file::AbstractString,
                       name::AbstractString;
                       correct::Bool = false,
                       only::OnlySpec = nothing,
                       skip::Vector{Symbol} = Symbol[],
                       quiet::Bool = false,
                       sev::Symbol = :all)
    path = String(file)
    isfile(path) || throw(ArgumentError("找不到文件：$path"))
    text = read(path, String)
    #= 整份文件解析不干净时切片也不可信：缺 `end` 会把后一个函数吞进前一个，
    #  切出来的「函数」根本不对号。与 checkfile 一致：整份不动，只报那一处 =#
    bad = synviol(path, text)
    if !isempty(bad)
        report(bad, 0; file = path, quiet, sev)
        return bad
    end
    src  = readsrc(path)
    defs = filter(d -> d.name == String(name), finddefs(src))
    isempty(defs) && throw(ArgumentError("在 $path 里找不到函数 $name"))
    #= 切片单独改：改动会挪行号，若一直拿原来的行号区间去过滤，
    #  后面几轮就改到函数外面去了，所以按「这一段的文本」改完再拼回去 =#
    ls   = split(text, '\n')
    rls  = selectrules(only, skip)
    out  = Violation[]
    nfix = 0
    for (a, b) ∈ reverse(sort!([(d.start, d.stop) for d ∈ defs]))
        1 ≤ a ≤ b ≤ length(ls) || continue
        seg = join(ls[a:b], "\n")
        #= 片自己解析不干净时往外扩到能解析为止：`blockend` 只认行首的开块关键字，
        #  短式定义跨行（`f(x) =` 换行接函数体）、`codeflavor = if …` 这种行内开块
        #  都会让 stop 少算一行，少个 `end` 的片是把规则喂给了半截代码 =#
        while b < length(ls) && b - a < 400 && isnothing(astof(seg))
            b  += 1
            seg = join(ls[a:b], "\n")
        end
        #= 扩到头仍解析不干净：只报不改。解析不了的片子上没有语法树可比，
        #  护栏管不到它，那就一步都不许迈 =#
        seg2, hits, n = scanfile(path, seg, rls, nothing, correct && !isnothing(astof(seg)))
        nfix += n
        if seg2 ≠ seg
            #= 切片末尾多出来的空行是「当整文件」造成的，拼回去时按原来的行尾空行数收掉 =#
            nt = 0
            for c ∈ Iterators.reverse(seg)
                c == '\n' ? (nt += 1) : break
            end
            seg2 = rstrip(seg2, '\n') * "\n"^nt
            ls   = vcat(ls[1:(a - 1)], split(seg2, '\n'), ls[(b + 1):end])
        end
        for v ∈ hits
            push!(out, Violation(v.rule, v.path, v.line + a - 1, v.col, v.msg, v.fix, v.span))
        end
    end
    text2 = join(ls, '\n')
    text2 == text || write(path, text2)
    report(out, nfix; file = path, quiet, sev)
    return out
end


"""
    walkpaths(root::AbstractString, ext::String)

Collect every file with the given extension under `root`, skipping `SKIPDIR`
"""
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


"""
    checkdir(dir::AbstractString; correct::Bool = false, only = nothing, skip = Symbol[],
             quiet = false, sev = :all)

Check every Julia file under one directory and print one summary at the end
"""
function checkdir(dir::AbstractString;
                  correct::Bool = false,
                  only::OnlySpec = nothing,
                  skip::Vector{Symbol} = Symbol[],
                  quiet::Bool = false,
                  sev::Symbol = :all)
    isdir(dir) || throw(ArgumentError("找不到文件夹：$dir"))
    out = Violation[]
    for f ∈ walkpaths(dir, ".jl")
        append!(out, checkfile(f; correct, only, skip, quiet, sev))
    end
    quiet || summarize(out)
    return out
end


#= 一边走一边按扩展名分派：.jl 走代码规则，.md 走公式规则 =#
"""
    checkall(root::AbstractString; correct::Bool = false, only = nothing, skip = Symbol[],
             quiet = false, sev = :all)

Check every Julia file and every markdown file under one directory, each by its own rules
"""
function checkall(root::AbstractString;
                  correct::Bool = false,
                  only::OnlySpec = nothing,
                  skip::Vector{Symbol} = Symbol[],
                  quiet::Bool = false,
                  sev::Symbol = :all)
    isdir(root) || throw(ArgumentError("找不到文件夹：$root"))
    out = Violation[]
    for f ∈ walkpaths(root, ".jl")
        append!(out, checkfile(f; correct, only, skip, quiet, sev))
    end
    for f ∈ walkpaths(root, ".md")
        append!(out, checkdoc(f; correct, only, skip, quiet, sev))
    end
    quiet || summarize(out)
    return out
end


"""
    checkdoc(file::AbstractString; correct::Bool = false, only = nothing, skip = Symbol[],
             quiet = false, sev = :all)

Check one markdown file against the formula rules, the text left unmasked

`LICENSE`、`COPYING`、`NOTICE` 开头的文件整份放过：法律文本要逐字保留，任何重排都等于
改了原文。
"""
function checkdoc(file::AbstractString;
                  correct::Bool = false,
                  only::OnlySpec = nothing,
                  skip::Vector{Symbol} = Symbol[],
                  quiet::Bool = false,
                  sev::Symbol = :all)
    path = String(file)
    isfile(path) || throw(ArgumentError("找不到文件：$path"))
    legalname(path) && return Violation[]
    text = read(path, String)
    text2, out, nfix = scanfile(path, text, pick(MDRULES, only, skip), nothing, correct;
                                mask = false)
    text2 == text || write(path, text2)
    report(out, nfix; file = path, quiet, sev)
    return out
end


"""
    check(target::AbstractString; correct::Bool = false, only = nothing, skip = Symbol[],
          quiet = false, sev = :all)

Check whatever the path is: a directory, a markdown file, or a Julia file

# Example
```julia
julia> check("docs");   # 目录里 .jl 与 .md 各走各的规则
julia> check("README.md"; quiet = true)
Violation[]
```
"""
function check(target::AbstractString;
               correct::Bool = false,
               only::OnlySpec = nothing,
               skip::Vector{Symbol} = Symbol[],
               quiet::Bool = false,
               sev::Symbol = :all)
    isdir(target) && return checkall(target; correct, only, skip, quiet, sev)
    isfile(target) || throw(ArgumentError("既不是文件也不是文件夹：$target"))
    endswith(target, ".md") && return checkdoc(target; correct, only, skip, quiet, sev)
    return checkfile(target; correct, only, skip, quiet, sev)
end


"""
    summarize(vs::Vector{Violation})

Print the closing box that counts errors, warnings and notes
"""
function summarize(vs::Vector{Violation})
    nerr = count(v -> issev(v.rule, :error), vs)
    nwrn = count(v -> issev(v.rule, :warn), vs)
    ninf = length(vs) - nerr - nwrn
    sumbox(stdout, length(vs), nerr, nwrn, ninf)
    return nothing
end


"""
    issev(id::Symbol, sev::Symbol)

Test whether the rule `id` carries the severity `sev`
"""
function issev(id::Symbol, sev::Symbol)
    r = ruleof(id)
    return r !== nothing && r.sev === sev
end


"""
    main(args::Vector{String})

Run the command line form: a path plus an optional `--correct` and `--error` / `--warn` / `--info`

# Example
```julia
julia> CodeStyle.main(["src", "--correct"])
julia> CodeStyle.main(["src", "--warn"])
```
"""
function main(args::Vector{String})
    correct = any(a -> a == "--correct", args)
    sev     = :all
    for (flag, name) ∈ ("--error" => :error, "--warn" => :warn, "--info" => :info)
        flag ∈ args && (sev = name)
    end
    rest = filter(a -> !startswith(a, "--"), args)
    if isempty(rest)
        println("用法：julia -m CodeStyle <路径> [--correct] [--error|--warn|--info]")
        return nothing
    end
    check(rest[1]; correct, sev)
    return nothing
end
