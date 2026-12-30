#= audit-markdown.jl —— 拿本机已装好的包的文档当 markdown 语料，整份改一遍再验三条硬指标

`audit-corpus.jl` / `audit-real.jl` 管 Julia 代码；这个脚本专管 markdown。`correct = true` 对
`.md` 的改动比代码更「肉眼看不出」——`md-paragraph-line` / `md-list-line` 会把折行的段与列表
续行并回一行、`md-space-*` 会补空格，所以要证明的不是「语法树没变」，而是这三条：

1. **只动空白**：把改前改后的文本都去掉所有空白字符，两串必须一模一样。并行、补空格、插空行
   都只动空白，一旦有非空白字符变了，就是真删了字。
2. **块结构不塌**：逐行认出块（`#` 标题、`|` 表格、``` 围栏、`-` 列表、`1.` 有序项），
   记下「种类 + 缩进」，前后两串必须一致。列表项的续行并进条目里是正确的，不算塌；
   但把一个列表项并进上一段、或把表格行并进正文，就会在这里露出来。
3. **收敛**：改完再跑一遍不许再动一个字节（`md-space-*` 补空格、`md-blank-*` 插空行一旦算错侧，
   会一轮一轮加下去）。

怎么跑（在本仓库根目录下）：

    julia --project=. examples/audit-markdown.jl
    julia --project=. examples/audit-markdown.jl 200

- 第一个参数：最多检查多少个 markdown 文件，缺省 `0` 表示全跑。
- 语料是 `DEPOT_PATH[1]/packages` 下每个包的 `.md` / `.markdown`，只读副本，不动你的包。

输出怎么读：

    markdown 语料 400 个
    动过的 162 个；非空白字符变了 0；第二轮还改 0；块结构变了 0

三条硬指标任意一条不为 0，就逐条列出文件名并以退出码 1 结束。`动过的` 只是「有多少份文档会被
这条规则重排」，不是失败。
=#


using CodeStyle

#= 去掉所有空白后比较：并行、补空格、插空行都只该动空白 =#
const WS = r"\s+"

#= 想限定范围就填目录，留空表示包根目录下所有包都算上 =#
const PICKS = String[]


"""
    mdfiles(root::String, cap::Int, picks::Vector{String})

Collect the markdown files of the newest version directory of every package, capped at `cap`
"""
function mdfiles(root::String, cap::Int, picks::Vector{String})
    out = String[]
    isdir(root) || return out
    names = isempty(picks) ? sort(readdir(root)) : picks
    for name ∈ names
        d = joinpath(root, name)
        isdir(d) || continue
        vers = sort(filter(v -> isdir(joinpath(d, v)), readdir(d)))
        isempty(vers) && continue
        for (dir, _, fs) ∈ walkdir(joinpath(d, last(vers)))
            for f ∈ fs
                (endswith(f, ".md") || endswith(f, ".markdown")) || continue
                push!(out, joinpath(dir, f))
            end
        end
    end
    sort!(out)
    return cap > 0 && length(out) > cap ? out[1:cap] : out
end


#= ATX 标题要求 `#` 后有空隙（`#237.` 是正文，不是标题），否则这份指标自己会误判 =#
"""
    blockkind(s::AbstractString)

Name the block a line opens, `"text"` when the line is just prose
"""
function blockkind(s::AbstractString)
    startswith(s, "```") && return "fence"
    startswith(s, "|") && return "table"
    m = match(r"^#+", s)
    if m !== nothing && length(m.match) ≤ 6
        k = length(m.match)
        (k == length(s) || s[k + 1] == ' ') && return "head" * string(k)
    end
    occursin(r"^[-*+]\s", s) && return "bullet"
    occursin(r"^\d+[.)]\s", s) && return "num"
    return "text"
end


"""
    blocks(txt::AbstractString)

List every block a document opens as `indent:kind`, so two versions can be compared
"""
function blocks(txt::AbstractString)
    keep = String[]
    for ln ∈ split(txt, '\n')
        s = lstrip(ln)
        k = blockkind(s)
        k == "text" && continue
        push!(keep, string(length(ln) - length(s)) * ":" * k)
    end
    return keep
end


"""
    main(args::Vector{String})

Run the audit and return the process exit code
"""
function main(args::Vector{String})
    root  = joinpath(first(DEPOT_PATH), "packages")
    cap   = isempty(args) ? 0 : parse(Int, args[1])
    files = mdfiles(root, cap, PICKS)
    if isempty(files)
        println("没找到 markdown 语料：$root")
        return 1
    end
    println("markdown 语料 ", length(files), " 个")
    work  = mktempdir()
    lost  = String[]
    again = String[]
    broke = String[]
    moved = 0
    for f ∈ files
        text = read(f, String)
        #= 副本要保留原来的文件名：规则按 basename 判「法律文本不动」 =#
        dir = joinpath(work, basename(dirname(dirname(f))))
        mkpath(dir)
        dst = joinpath(dir, basename(f))
        write(dst, text)
        checkdoc(dst; correct = true, quiet = true)
        got = read(dst, String)
        got == text || (moved += 1)
        replace(got, WS => "") == replace(text, WS => "") || push!(lost, f)
        blocks(got) == blocks(text) || push!(broke, f)
        write(dst, got)
        checkdoc(dst; correct = true, quiet = true)
        read(dst, String) == got || push!(again, f)
    end
    rm(work; recursive = true, force = true)
    println("动过的 $moved 个；非空白字符变了 $(length(lost))；第二轮还改 $(length(again))；" *
            "块结构变了 $(length(broke))")
    for f ∈ lost
        println("  ✗ 内容被动 ", relpath(f, root))
    end
    for f ∈ broke
        println("  ✗ 块结构塌 ", relpath(f, root))
    end
    for f ∈ again
        println("  ✗ 不收敛 ", relpath(f, root))
    end
    return isempty(lost) && isempty(again) && isempty(broke) ? 0 : 1
end


exit(main(ARGS))
