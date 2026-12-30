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


#= 一段一行、列表正文也一行：空行隔开的一段正文就该是一行，列表条目的正文同样；表格、引用、代码、标题各自成块不算 =#
const MDPARALN = Symbol("md-paragraph-line")
const MDLISTLN = Symbol("md-list-line")


#= 一行的角色：:skip 自成一块不与上下相并，:bullet 是列表项，:text 是正文 =#
"""
    linekind(src::Src, i::Int, fnce::BitVector)

Classify a line as `:skip` (own block), `:bullet` (list item) or `:text` (prose that may be joined)

缩进代码不在这里判：它要相对列表项的正文缩进算，交给 `linekinds`。
"""
function linekind(src::Src, i::Int, fnce::BitVector)
    fnce[i] && return :skip
    raw = rline(src, i)
    s   = lstrip(raw)
    isempty(s) && return :skip
    startswith(s, "```") && return :skip
    startswith(s, "|") && return :skip                 #= 表格 =#
    startswith(s, ">") && return :skip                 #= 引用 =#
    startswith(s, ":::") && return :skip
    startswith(s, "<") && return :skip                 #= 内嵌 HTML =#
    isheading(ovec(src, i)) && return :skip
    occursin(r"^[-=*_]{3,}$", s) && return :skip       #= 分隔线、setext 下划线 =#
    occursin(r"^\[[^\]]*\]:", s) && return :skip       #= 链接与脚注的定义 =#
    occursin(r"^[-*+]\s", s) && return :bullet
    occursin(r"^\d+[.)]\s", s) && return :bullet
    return :text
end


"""
    indentof(raw::AbstractString)

Return the width of a line's leading blank in characters
"""
indentof(raw::AbstractString) = length(raw) - length(lstrip(raw))


"""
    bulletlen(s::AbstractString)

Return the width of a list marker plus the blank after it, so `- x` gives 2 and `1. x` gives 3
"""
function bulletlen(s::AbstractString)
    m = match(r"^([-*+]|\d+[.)])\s+", s)
    return m === nothing ? 2 : length(m.match)
end


#= 列表项的续行单独标一类，免得段落规则和列表规则抢同一处 =#
"""
    linekinds(src::Src)

Classify every line, marking every line that belongs to a list item body as `:cont`

栈里存「还开着的每一层列表项的正文缩进」：比它深的是续行，比它深 4 格以上的是条目里的
缩进代码，比它浅但上一行不是空行的算懒惰续行（CommonMark 里那仍是条目正文的一部分，
并回去渲染一模一样）。
"""
function linekinds(src::Src)
    fnce  = fences(src)
    n     = length(src.lines)
    kind  = Vector{Symbol}(undef, n)
    stack = Int[]
    for i ∈ 1:n
        raw = rline(src, i)
        ind = indentof(raw)
        if isempty(strip(raw))
            empty!(stack)
            kind[i] = :skip
            continue
        end
        if !fnce[i] && ind ≥ (isempty(stack) ? 4 : stack[end] + 4)
            kind[i] = :skip                            #= 缩进代码 =#
            continue
        end
        k = linekind(src, i, fnce)
        if k == :skip
            while !isempty(stack) && ind < stack[end]
                pop!(stack)
            end
            kind[i] = :skip
        elseif k == :bullet
            while !isempty(stack) && stack[end] > ind
                pop!(stack)
            end
            push!(stack, ind + bulletlen(lstrip(raw)))
            kind[i] = :bullet
        elseif isempty(stack)
            kind[i] = :text
        else
            kind[i] = :cont
        end
    end
    return kind
end


#= 宽字符：汉字与全角标点 =#
"""
    iswide(c::Char)

Test whether `c` is a CJK ideograph or a full-width punctuation mark
"""
function iswide(c::Char)
    iscjk(c) && return true
    return '\u3000' ≤ c ≤ '\u303F' || '\uFF01' ≤ c ≤ '\uFF65'
end


#= 西文词、数字与行内代码的反引号：汉字紧挨它们要留一格，这是 md-space-* 的要求 =#
"""
    isasciiword(c::Char)

Test whether `c` is a Latin letter, a digit or an inline-code backtick
"""
isasciiword(c::Char) = isascii(c) && (isletter(c) || isdigit(c) || c == '`')


"""
    joinfix(a::Char, b::Char)

Return the glue used when `a` (end of a line) and `b` (start of the next) are put on one line

紧贴优先：全角标点那一侧本来就不用空格（`：` 后直接接上 `\`code\`` 才是中文的排法）。
汉字紧挨西文词、数字、行内代码时要补一格，否则并完还得让 `md-space-*` 再改一遍、不收敛。
"""
function joinfix(a::Char, b::Char)
    (iswide(a) || iswide(b)) || return " "
    iscjk(a) && isasciiword(b) && return " "
    iscjk(b) && isasciiword(a) && return " "
    return ""
end


#= 行尾两个空格或一个反斜杠是有意的硬换行，不能并 =#
"""
    hardbreak(raw::AbstractString)

Test whether a line ends with a markdown hard break
"""
hardbreak(raw::AbstractString) = endswith(raw, "  ") || endswith(raw, "\\")


"""
    joinspan(src::Src, i::Int)

Return the character range covering the break after line `i` plus the next line's indent
"""
function joinspan(src::Src, i::Int)
    ind = length(rline(src, i + 1)) - length(lstrip(rline(src, i + 1)))
    return (src.lines[i].stop + 1):(src.lines[i + 1].start + ind - 1)
end


#= 法律文本要逐字保留，重排一遍就等于改了原文 =#
"""
    legalname(path::AbstractString)

Test whether `path` names a legal text (`LICENSE` / `COPYING` / `NOTICE`) that must stay verbatim
"""
function legalname(path::AbstractString)
    return occursin(r"^(LICEN[CS]E|COPYING|NOTICE)", basename(path))
end


"""
    rnmdparagraphline(src::Src)

Report a paragraph spread over several lines and join each break back

一段正文占一行：空行隔开的一段里，相邻两行只要都是正文，就把换行并掉。列表项单独成行
（它自己要一行一条），所以碰到列表就断开；表格、引用、标题、围栏、缩进代码、内嵌 HTML、
链接定义各有各的块，整行不碰；行尾两个空格或反斜杠是有意的硬换行，也不碰。
两侧只要有一侧是汉字或全角标点就紧贴，纯西文之间补一格。LICENSE / COPYING / NOTICE
这类法律文本整份放过。
"""
function rnmdparagraphline(src::Src)
    out  = Violation[]
    n    = length(src.lines)
    kind = linekinds(src)
    for i ∈ 1:(n - 1)
        (kind[i] == :text && kind[i + 1] == :text) || continue
        raw = rline(src, i)
        hardbreak(raw) && continue
        #= 两侧贴着的字符决定并起来要不要空格 =#
        a  = last(rstrip(raw))
        b  = first(lstrip(rline(src, i + 1)))
        ci = src.lines[i].start + length(rstrip(raw)) - 1
        push!(out, viol(src, MDPARALN, ci, "一段正文占一行，别在中间断行",
                        fix = joinfix(a, b), span = joinspan(src, i)))
    end
    return out
end


"""
    liststop(src::Src, i::Int, kind::Vector{Symbol})

Return the last line of the list item that starts at line `i`
"""
function liststop(src::Src, i::Int, kind::Vector{Symbol})
    stop = i
    for j ∈ (i + 1):length(kind)
        kind[j] == :cont || break
        stop = j
    end
    return stop
end


#= 图片、`$$` 公式要独占行，含它们的条目整条不动 =#
"""
    hasblock(src::Src, i::Int, stop::Int)

Test whether the list item `i:stop` carries an image or a `\$\$` formula
"""
function hasblock(src::Src, i::Int, stop::Int)
    for j ∈ i:stop
        raw = rline(src, j)
        occursin(r"!\[[^\]]*\]", raw) && return true
        occursin("\$\$", raw) && return true
    end
    return false
end


"""
    rnmdlistline(src::Src)

Report a list item spread over several lines and join its body back to one line

列表的正文也占一行：`-`、`+`、`*`、`1.` 条目的续行并回条目，空格策略同段落规则。缩进
比条目正文深的是续行，不缩进但上一行不是空行的「懒惰续行」也算（CommonMark 里那本来就
是条目正文的一部分，并回去渲染一模一样）；下一层列表各管各的，自己也并。碰上空行、
表格、引用、围栏、缩进代码就断开；条目正文里有图片（`![…](…)`）或 `\$\$` 公式的整条
不动，那些本来就要独占行，行内公式 `\$…\$` 不算。法律文本整份放过。
"""
function rnmdlistline(src::Src)
    out  = Violation[]
    kind = linekinds(src)
    n    = length(src.lines)
    for i ∈ 1:n
        kind[i] == :bullet || continue
        stop = liststop(src, i, kind)
        stop > i || continue
        hasblock(src, i, stop) && continue
        for j ∈ i:(stop - 1)
            raw = rline(src, j)
            hardbreak(raw) && continue
            a  = last(rstrip(raw))
            b  = first(lstrip(rline(src, j + 1)))
            ci = src.lines[j].start + length(rstrip(raw)) - 1
            push!(out, viol(src, MDLISTLN, ci, "列表正文也占一行，别在中间断行",
                            fix = joinfix(a, b), span = joinspan(src, j)))
        end
    end
    return out
end


registermd!(Rule(MDPARALN,
                 "一段正文占一行",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdparagraphline))
registermd!(Rule(MDLISTLN,
                 "列表正文占一行",
                 "docs/md-style.md § 其他内容书写规范",
                 :error,
                 true,
                 rnmdlistline))
