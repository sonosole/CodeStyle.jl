# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   报告：把违规印成「文件:行:列 + 规则 + 文档出处 + 那行代码」
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  出处分三层：哪一行的哪个字符，哪条规则，规则出自规范的哪一节
#  只要有一处还违规，终端里就能一路点到 docs 里对应的那一句
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    SEVMARK

Map a severity to the mark printed in front of a finding
"""
const SEVMARK = Dict(:error => "✗", :warn => "!", :info => "·")

#= 三个层级各一个颜色：红 error、黄 warn、蓝 info；管道里自动退成纯文本 =#
"""
    SEVCOLOR

Map a severity to its terminal colour: red error, yellow warn, blue info
"""
const SEVCOLOR = Dict(:error => "\e[31m", :warn => "\e[33m", :info => "\e[34m")
const COLOROFF = "\e[0m"


"""
    coloron(io::IO)

Test whether colour should be used: a terminal without `NO_COLOR`, or `CLICOLOR_FORCE`

# Example
```julia
julia> ENV["NO_COLOR"] = "1"; CodeStyle.coloron(stdout)
false
```
"""
function coloron(io::IO)
    haskey(ENV, "NO_COLOR") && return false
    io isa Base.TTY && return true
    return get(ENV, "CLICOLOR_FORCE", "") ∈ ("1", "true")
end


"""
    paint(io::IO, sev::Symbol, s::AbstractString)

Wrap `s` in the colour of `sev`, unchanged when colour is off
"""
function paint(io::IO, sev::Symbol, s::AbstractString)
    coloron(io) || return s
    return SEVCOLOR[sev] * s * COLOROFF
end


"""
    sevname(sev::Symbol)

Return the name of a severity padded to one width
"""
function sevname(sev::Symbol)
    sev === :error && return "error"
    sev === :warn  && return "warn "
    return "info "
end


#= 一条违规印三行：位置 + 错因 + 出处 / 那行源码 / 怎么改 =#
"""
    showviol(io::IO, v::Violation, text::String; numw::Int = 2)

Print one finding as three lines: where and which rule, the source line, how to fix it

第一行是「标记 + 文件 + 错因 + 文档出处」，文件名只出现一次；`numw` 是整份报告里
行号的最大位数，用来把行号右对齐成一列。
"""
function showviol(io::IO, v::Violation, text::String; numw::Int = 2)
    r     = ruleof(v.rule)
    title = r === nothing ? string(v.rule) : r.title
    sect  = r === nothing ? "" : "（" * r.sect * "）"
    sev   = r === nothing ? :warn : r.sev
    println(io, paint(io, sev, SEVMARK[sev]), " ", v.path, " ", title, " ", sect)
    src  = parsesrc(v.path, text)
    i    = clamp(v.line, 1, length(src.lines))
    code = rline(src, i)
    println(io, "  ", lpad(i, numw), " │ ", code)
    println(io, "  ╵ ", paint(io, sev, v.msg))
    return nothing
end



#= 汇总一行：error / warn / info 各几处 =#
"""
    iserror(v::Violation)

Test whether the rule behind `v` is an error
"""
function iserror(v::Violation)
    r = ruleof(v.rule)
    return r !== nothing && r.sev === :error
end


#= 只要警告 =#
"""
    iswarn(v::Violation)

Test whether the rule behind `v` is a warning
"""
function iswarn(v::Violation)
    r = ruleof(v.rule)
    return r !== nothing && r.sev === :warn
end


#= 末尾汇总套一圈框：框宽跟着内容走，颜色码不参与量宽 =#
"""
    sumbox(io::IO, total::Int, nerr::Int, nwrn::Int, ninf::Int)

Print the closing summary inside a box whose width follows the text
"""
function sumbox(io::IO, total::Int, nerr::Int, nwrn::Int, ninf::Int)
    plain = "合计 $total 处：error $nerr / warn $nwrn / info $ninf"
    edge  = "━"^(widths(plain) + 2)
    println(io, "┍", edge, "┑")
    println(io, "│ 合计 ", total, " 处：",
            paint(io, :error, "error $nerr"), " / ",
            paint(io, :warn, "warn $nwrn"), " / ",
            paint(io, :info, "info $ninf"), " │")
    println(io, "┕", edge, "┙")
    return nothing
end


"""
    SEVOPTS

The values `sev` accepts: `:all` plus the three severities
"""
const SEVOPTS = (:all, :error, :warn, :info)


"""
    checksev(sev::Symbol)

Return `sev` when it is one of `SEVOPTS`, throw `ArgumentError` otherwise
"""
function checksev(sev::Symbol)
    sev ∈ SEVOPTS && return sev
    throw(ArgumentError("sev 只能是 :all / :error / :warn / :info，收到 $sev"))
end


"""
    keepsev(v::Violation, sev::Symbol)

Test whether a finding of severity `sev` should be printed
"""
function keepsev(v::Violation, sev::Symbol)
    sev === :all && return true
    r = ruleof(v.rule)
    return r !== nothing && r.sev === sev
end


"""
    report(vs::Vector{Violation}, nfix::Int; file::String = "", quiet::Bool = false, sev::Symbol = :all)

Print every finding of one pass plus the closing summary, `quiet` returning them untouched

`sev` 只挑某一层印出来（`:error` / `:warn` / `:info`，缺省 `:all` 全印）。末尾的合计
永远按全部违规算，括号里另外标出这一层占几处，免得「只看警告」时误以为总数变了。
"""
function report(vs::Vector{Violation},
                nfix::Int;
                file::String = "",
                quiet::Bool = false,
                sev::Symbol = :all)
    quiet && return vs
    checksev(sev)
    if isempty(vs)
        nfix > 0 && println("✓ ", file, " 已自动修正 ", nfix, " 处")
        return vs
    end
    println("── ", isempty(file) ? "检查结果" : file, " ──")
    shown = [v for v ∈ vs if keepsev(v, sev)]
    sev === :all || println("  只看 ", string(sev), "，共 ", length(shown), " 处")
    cache = Dict{String, String}()
    numw  = maximum(v -> ndigits(v.line), shown; init = 1)
    for v ∈ shown
        text = get!(cache, v.path) do
            isfile(v.path) ? read(v.path, String) : ""
        end
        showviol(stdout, v, text; numw)
    end
    sev === :all || isempty(shown) && println("  这一层没有")
    nfix > 0 && println("  已自动修正 ", nfix, " 处")
    nerr = count(v -> iserror(v), vs)
    nwrn = count(v -> iswarn(v), vs)
    ninf = length(vs) - nerr - nwrn
    sumbox(stdout, length(vs), nerr, nwrn, ninf)
    return vs
end
