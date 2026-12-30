# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   Markdown 公式：$ $ 不留空格、宏不写双反斜杠、标题不转义点
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  文档不走 Julia 掩码，代码围栏之外才有意义，
#  所以先把 ``` 围栏内的行标掉，剩下的按行扫 $ 与反斜杠
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const MDDOLLAR = Symbol("md-dollar-space")
const MDBACKSL = Symbol("md-double-backslash")
const MDESCDOT = Symbol("md-escaped-dot")
const MDSPAN   = Symbol("md-formula-span")
const MDTBLANK = Symbol("md-blank-table")
const MDHBLANK = Symbol("md-blank-heading")
const MDFBLANK = Symbol("md-blank-fence")
const MDGAPNUM = Symbol("md-space-number")
const MDGAPCOD = Symbol("md-space-code")


#= 围栏行与围栏内的行 =#
"""
    fences(src::Src)

Mark the code fence lines and everything inside them
"""
function fences(src::Src)
    infence = falses(length(src.lines))
    on      = false
    for i ∈ 1:length(src.lines)
        s = lstrip(rline(src, i))
        if startswith(s, "```")
            infence[i] = true
            on = !on
            continue
        end
        infence[i] = on
    end
    return infence
end


#= 行内反引号区间：里面是代码示例，公式与宏的规矩不适用 =#
"""
    codespans(v::Vector{Char})

Return the ranges covered by inline code spans, backtick runs matched in pairs
"""
function codespans(v::Vector{Char})
    sp = Tuple{Int, Int}[]
    k  = 1
    while k ≤ length(v)
        v[k] == '`' || (k += 1; continue)
        n = 0
        while k + n ≤ length(v) && v[k + n] == '`'
            n += 1
        end
        j      = k + n
        closed = 0
        while j ≤ length(v)
            if v[j] == '`'
                m = 0
                while j + m ≤ length(v) && v[j + m] == '`'
                    m += 1
                end
                if m == n
                    closed = j + m - 1
                    break
                end
                j += m
            else
                j += 1
            end
        end
        if closed > 0
            push!(sp, (k, closed))
            k = closed + 1
        else
            k += n
        end
    end
    return sp
end


#= 字符位置 k 是否落在某个反引号区间里 =#
"""
    incode(sp::Vector{Tuple{Int, Int}}, k::Int)

Test whether position `k` falls inside one of the inline code spans
"""
function incode(sp::Vector{Tuple{Int, Int}}, k::Int)
    for (a, b) ∈ sp
        a ≤ k ≤ b && return true
    end
    return false
end


#= 行内 $ 的位置：跳过 $$、转义与反引号里的示例 =#
"""
    dollars(v::Vector{Char})

Return the positions of inline formula dollars, skipping `\$\$`, escapes and code spans
"""
function dollars(v::Vector{Char})
    pos = Int[]
    sp  = codespans(v)
    k   = 1
    while k ≤ length(v)
        if v[k] == '\\'
            k += 2
            continue
        end
        if v[k] == '$'
            if k < length(v) && v[k + 1] == '$'
                k += 2
                continue
            end
            incode(sp, k) && (k += 1; continue)
            push!(pos, k)
        end
        k += 1
    end
    return pos
end


"""
    rnmddollar(src::Src)

Report a space just inside an inline formula's `\$` and delete it
"""
function rnmddollar(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for i ∈ 1:length(src.lines)
        fnce[i] && continue
        v  = ovec(src, i)
        ps = dollars(v)
        length(ps) ≥ 2 && isodd(length(ps)) && continue
        k = 1
        while k + 1 ≤ length(ps)
            a, b = ps[k], ps[k + 1]
            if a + 1 ≤ length(v) && v[a + 1] == ' '
                ci = src.lines[i].start + a
                push!(out, viol(src, MDDOLLAR, ci - 1, "行内公式的 \$ 后面不留空格",
                                fix = "", span = ci:ci))
            end
            if b - 1 ≥ 1 && v[b - 1] == ' '
                ci = src.lines[i].start + b - 2
                push!(out, viol(src, MDDOLLAR, ci, "行内公式的 \$ 前面不留空格",
                                fix = "", span = ci:ci))
            end
            k += 2
        end
    end
    return out
end


"""
    rnmddoublebackslash(src::Src)

Report a macro written with a doubled backslash, which is a line break in LaTeX
"""
function rnmddoublebackslash(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for i ∈ 1:length(src.lines)
        fnce[i] && continue
        v  = ovec(src, i)
        sp = codespans(v)
        k  = 1
        while k < length(v)
            if v[k] == '\\' && v[k + 1] == '\\' && k + 2 ≤ length(v) && isletter(v[k + 2])
                incode(sp, k) && (k += 2; continue)
                ci = src.lines[i].start + k - 1
                push!(out, viol(src, MDBACKSL, ci, "宏只写一个反斜杠，双反斜杠是换行符",
                                fix = "", span = ci:ci))
                k += 2
                continue
            end
            k += 1
        end
    end
    return out
end


"""
    rnmdescapeddot(src::Src)

Report a dot escaped inside a heading
"""
function rnmdescapeddot(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for i ∈ 1:length(src.lines)
        fnce[i] && continue
        v = ovec(src, i)
        length(v) ≥ 4 && v[1] == '#' || continue
        for k ∈ 2:(length(v) - 1)
            if v[k] == '\\' && v[k + 1] == '.'
                ci = src.lines[i].start + k - 1
                push!(out, viol(src, MDESCDOT, ci, "标题里的点不转义",
                                fix = "", span = ci:ci))
            end
        end
    end
    return out
end


"""
    rnmdspan(src::Src)

Report an inline formula whose `\$` is left unpaired on the line
"""
function rnmdspan(src::Src)
    out  = Violation[]
    fnce = fences(src)
    n    = length(src.lines)
    for i ∈ 1:n
        fnce[i] && continue
        v  = ovec(src, i)
        ps = dollars(v)
        isodd(length(ps)) || continue
        # 下一段非空文字里还有 $ 才算「公式跨行」，否则只是正文里提到 $ 这个字符
        j = i + 1
        while j ≤ n && isempty(strip(String(ovec(src, j))))
            j += 1
        end
        j ≤ n || continue
        isempty(dollars(ovec(src, j))) && continue
        push!(out, viol(src, MDSPAN, src.lines[i].start + first(ps) - 1,
                        "行内公式不跨行：这一行的 \$ 没有配成对"))
    end
    return out
end


registermd!(Rule(MDDOLLAR,
                 "公式 \$ 不带空格",
                 "docs/md-style.md § 1.1 行内公式",
                 :error,
                 true,
                 rnmddollar))
registermd!(Rule(MDBACKSL,
                 "宏不写双反斜杠",
                 "docs/md-style.md § 5 禁止清单",
                 :error,
                 true,
                 rnmddoublebackslash))
registermd!(Rule(MDESCDOT,
                 "标题点不转义",
                 "docs/md-style.md § 5 禁止清单",
                 :error,
                 true,
                 rnmdescapeddot))
registermd!(Rule(MDSPAN,
                 "公式不跨行",
                 "docs/md-style.md § 5 禁止清单",
                 :warn,
                 false,
                 rnmdspan))


#= 块的前后各要一个空行：表格、标题、代码段 =#
"""
    GAPWHAT

Map a block kind to the rule id and the Chinese name used when its blank line is missing
"""
const GAPWHAT = Dict(:table   => (MDTBLANK, "表格"),
                     :heading => (MDHBLANK, "标题"),
                     :fence   => (MDFBLANK, "代码段"))


"""
    beforegap(src::Src, i::Int, kind::Symbol)

Return the finding for a missing blank line before a block, `nothing` when it is there
"""
function beforegap(src::Src, i::Int, kind::Symbol)
    rid, what = GAPWHAT[kind]
    i ≤ 1 && return nothing
    isblank(src, i - 1) && return nothing
    ci = src.lines[i].start
    return viol(src, rid, ci, "$what 之前空一行", fix = nl(src), span = ci:(ci - 1))
end


"""
    aftergap(src::Src, i::Int, kind::Symbol)

Return the finding for a missing blank line after a block, `nothing` when it is there
"""
function aftergap(src::Src, i::Int, kind::Symbol)
    rid, what = GAPWHAT[kind]
    i ≥ length(src.lines) && return nothing
    isblank(src, i + 1) && return nothing
    ci = src.lines[i + 1].start
    return viol(src, rid, ci, "$what 之后空一行", fix = nl(src), span = ci:(ci - 1))
end


"""
    addgap!(out::Vector{Violation}, v::Union{Nothing, Violation})

Append the finding when there is one
"""
function addgap!(out::Vector{Violation}, v::Union{Nothing, Violation})
    isnothing(v) || push!(out, v)
    return out
end


#= 连续的表格行 =#
"""
    tableruns(src::Src, fnce::BitVector)

Return the ranges of consecutive table rows outside code fences
"""
function tableruns(src::Src, fnce::BitVector)
    runs = UnitRange{Int}[]
    n    = length(src.lines)
    i    = 1
    while i ≤ n
        (fnce[i] || !startswith(lstrip(rline(src, i)), "|")) && (i += 1; continue)
        j = i
        while j < n && !fnce[j + 1] && startswith(lstrip(rline(src, j + 1)), "|")
            j += 1
        end
        push!(runs, i:j)
        i = j + 1
    end
    return runs
end


#= 连续的代码围栏行 =#
"""
    fenceruns(src::Src, fnce::BitVector)

Return the ranges of consecutive fence lines
"""
function fenceruns(src::Src, fnce::BitVector)
    runs = UnitRange{Int}[]
    n    = length(src.lines)
    i    = 1
    while i ≤ n
        fnce[i] || (i += 1; continue)
        j = i
        while j < n && fnce[j + 1]
            j += 1
        end
        push!(runs, i:j)
        i = j + 1
    end
    return runs
end


#= 标题行：`#` 到 `######` 加一个空格 =#
"""
    isheading(v::Vector{Char})

Test whether the line is an ATX heading of at most six levels
"""
function isheading(v::Vector{Char})
    isempty(v) && return false
    v[1] == '#' || return false
    k = 0
    while k < length(v) && v[k + 1] == '#'
        k += 1
    end
    k ≤ 6 || return false
    return k == length(v) || v[k + 1] == ' '
end


"""
    rnmdtableblank(src::Src)

Report a table without a blank line above and below it
"""
function rnmdtableblank(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for r ∈ tableruns(src, fnce)
        addgap!(out, beforegap(src, first(r), :table))
        addgap!(out, aftergap(src, last(r), :table))
    end
    return out
end


"""
    rnmdheadingblank(src::Src)

Report a heading without a blank line above and below it
"""
function rnmdheadingblank(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for i ∈ 1:length(src.lines)
        (fnce[i] || !isheading(ovec(src, i))) && continue
        addgap!(out, beforegap(src, i, :heading))
        addgap!(out, aftergap(src, i, :heading))
    end
    return out
end


"""
    rnmdfenceblank(src::Src)

Report a code fence without a blank line above and below it
"""
function rnmdfenceblank(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for r ∈ fenceruns(src, fnce)
        addgap!(out, beforegap(src, first(r), :fence))
        addgap!(out, aftergap(src, last(r), :fence))
    end
    return out
end


registermd!(Rule(MDTBLANK,
                 "表格前后空一行",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdtableblank))
registermd!(Rule(MDHBLANK,
                 "标题前后空一行",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdheadingblank))
registermd!(Rule(MDFBLANK,
                 "代码段前后空一行",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdfenceblank))


#= 汉字：CJK 统一表意文字与扩展 A =#
"""
    iscjk(c::Char)

Test whether `c` is a CJK ideograph
"""
function iscjk(c::Char)
    return '\u3400' ≤ c ≤ '\u4DBF' || '\u4E00' ≤ c ≤ '\u9FFF' || '\uF900' ≤ c ≤ '\uFAFF'
end


#= 汉字和数字之间、汉字和行内代码之间各空一格 =#
"""
    rnmdnumbergap(src::Src)

Report a Chinese character glued to a digit and put one space between them
"""
function rnmdnumbergap(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for i ∈ 1:length(src.lines)
        fnce[i] && continue
        v  = ovec(src, i)
        sp = codespans(v)
        for j ∈ 1:length(v)
            isdigit(v[j]) || continue
            incode(sp, j) && continue
            left  = j > 1 && iscjk(v[j - 1])
            right = j < length(v) && iscjk(v[j + 1])
            (left || right) || continue
            #= 空格补在贴汉字的那一侧，补错侧会一轮一轮加下去 =#
            at = left ? j : j + 1
            ci = src.lines[i].start + at - 1
            push!(out, viol(src, MDGAPNUM, ci, "汉字与数字之间空一格",
                            fix = " ", span = ci:(ci - 1)))
        end
    end
    return out
end


"""
    rnmdcodegap(src::Src)

Report a Chinese character glued to an inline code span and put one space between them
"""
function rnmdcodegap(src::Src)
    out  = Violation[]
    fnce = fences(src)
    for i ∈ 1:length(src.lines)
        fnce[i] && continue
        v  = ovec(src, i)
        for (a, b) ∈ codespans(v)
            if a ≥ 2 && iscjk(v[a - 1])
                ci = src.lines[i].start + a - 1
                push!(out, viol(src, MDGAPCOD, ci, "汉字与行内代码之间空一格",
                                fix = " ", span = ci:(ci - 1)))
            end
            if b < length(v) && iscjk(v[b + 1])
                ci = src.lines[i].start + b
                push!(out, viol(src, MDGAPCOD, ci, "行内代码与汉字之间空一格",
                                fix = " ", span = ci:(ci - 1)))
            end
        end
    end
    return out
end


registermd!(Rule(MDGAPNUM,
                 "汉字数字间空格",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdnumbergap))
registermd!(Rule(MDGAPCOD,
                 "行内代码两侧空格",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdcodegap))


#= 逗号后面不换行：断在逗号上是纯排版噪音，读起来像半句话 =#
const MDCOMBRK = Symbol("md-comma-break")

const COMCJK = '，'
const COMASCII = ','


#= 下一行是不是开了一个新块：列表项、标题、引用、表格、围栏、缩进代码 =#
"""
    blockstart(w::AbstractString)

Test whether a line opens a new block, so that joining the line above into it would break the layout
"""
function blockstart(w::AbstractString)
    s = lstrip(w)
    isempty(s) && return true
    length(w) - length(s) ≥ 4 && return true          #= 缩进代码块 =#
    startswith(s, "```") && return true
    startswith(s, "|") && return true
    startswith(s, ">") && return true
    startswith(s, ":::") && return true
    startswith(s, "#") && return true
    occursin(r"^[-*+]\s", s) && return true
    occursin(r"^\d+[.)]\s", s) && return true
    return startswith(s, "---") || startswith(s, "***") || startswith(s, "___")
end


"""
    rnmdcommabreak(src::Src)

Report a line broken right after a comma in prose or a heading, and join it back

只处理正文与标题：围栏代码块里、行内代码里的逗号不管；下一行开着新块（列表、标题、引用、表格、
围栏、缩进代码）时不断言——把两行并起来会把布局并坏。中文逗号后不留空格，半角逗号后补一格。
"""
function rnmdcommabreak(src::Src)
    out  = Violation[]
    fnce = fences(src)
    n    = length(src.lines)
    for i ∈ 1:(n - 1)
        fnce[i] && continue
        v = ovec(src, i)
        k = length(v)
        while k ≥ 1 && v[k] == ' '
            k -= 1
        end
        k ≥ 1 || continue
        v[k] ∈ (COMCJK, COMASCII) || continue
        incode(codespans(v), k) && continue
        #= 标题是单行块：这一行已经收尾，下面那行是另一段，不能并进来 =#
        isheading(v) && continue
        startswith(lstrip(rline(src, i)), "|") && continue
        fnce[i + 1] && continue
        w = rline(src, i + 1)
        blockstart(w) && continue
        ind = length(w) - length(lstrip(w))
        ci  = src.lines[i].start + k - 1
        #= 删掉这一处换行与下一行的行首缩进；没有缩进时 b 正好落在换行符上 =#
        push!(out, viol(src, MDCOMBRK, ci, "逗号后面不换行",
                        fix = v[k] == COMCJK ? "" : " ",
                        span = (src.lines[i].stop + 1):(src.lines[i + 1].start + ind - 1)))
    end
    return out
end


registermd!(Rule(MDCOMBRK,
                 "逗号后不换行",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdcommabreak))
