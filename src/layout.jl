# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   版面视图：括号深度、续行判定、结构体区间、行内列号
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  缩进对齐类的规则统统要跳过「续行」，否则拆开的签名、
#  多行字面量会被当成缩进错误；这里一次算好，规则只管用
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    CONTTAIL

Hold the characters that make the next line a continuation of this one
"""
const CONTTAIL = Set{Char}(collect("=,+-*/&|∈≤≥≠≈·×÷([{:∘"))


#= 每行行首的括号深度（本行尚未计入） =#
"""
    depths(src::Src)

Return the bracket depth at the start of every line
"""
function depths(src::Src)
    d   = zeros(Int, length(src.lines))
    cur = 0
    for i ∈ 1:length(src.lines)
        d[i] = cur
        for j ∈ src.lines[i]
            src.code[j] || continue
            c = src.chars[j]
            c ∈ ('(', '[', '{') && (cur += 1)
            c ∈ (')', ']', '}') && (cur -= 1)
        end
    end
    return d
end


"""
    tailchar(v::Vector{Char})

Return the last character of `v` that is not a space
"""
function tailchar(v::Vector{Char})
    for k ∈ length(v):-1:1
        v[k] == ' ' && continue
        return v[k]
    end
    return ' '
end


#= 续行：行首还在括号里，或上一行以逗号 / 运算符收尾 =#
"""
    contmarks(src::Src)

Mark the lines that continue the line above: still inside brackets, or after an operator
"""
function contmarks(src::Src)
    d  = depths(src)
    ok = falses(length(src.lines))
    for i ∈ 1:length(src.lines)
        if d[i] > 0
            ok[i] = true
        elseif i > 1 && !isblank(src, i - 1) && tailchar(mvec(src, i - 1)) ∈ CONTTAIL
            ok[i] = true
        end
    end
    return ok
end


#= 字符列号 → 显示列号（东亚宽字符算两格） =#
"""
    dispcol(code::String, ci::Int)

Turn character column `ci` into a screen column, wide characters counting two
"""
function dispcol(code::String, ci::Int)
    n = clamp(ci - 1, 0, length(code))
    return n == 0 ? 1 : textwidth(first(code, n)) + 1
end


"""
    insquare(chars::Vector{Char}, code::BitVector)

Mark every character that sits inside an unclosed `[`, which is where matrix columns live

矩阵字面量 `[a -b]` 里，两个元素之间只靠空格分开：只看掩码视图分不出
「`a - b` 少写了右边空格」和「`a`、`-b` 两列」，所以要按位置判一判。
"""
function insquare(chars::Vector{Char}, code::BitVector)
    sq = falses(length(chars))
    d  = 0
    for i ∈ eachindex(chars)
        sq[i] = d > 0
        code[i] || continue
        chars[i] == '[' && (d += 1)
        chars[i] == ']' && (d -= 1)
    end
    return sq
end


"""
    closeparen(src::Src, open::Int)

Return the index of the `)` that closes the `(` at `open`, 0 when it never closes
"""
function closeparen(src::Src, open::Int)
    d = 0
    for j ∈ open:length(src.chars)
        src.code[j] || continue
        c = src.chars[j]
        c == '(' && (d += 1)
        if c == ')'
            d -= 1
            d == 0 && return j
        end
    end
    return 0
end


"""
    joinspan(src::Src, a::Int, b::Int)

Flatten the characters `a:b` onto one line, `nothing` when a break cannot be undone

只压「逗号 / 分号 / 左括号之后」的换行：那里换行纯粹是排版，压成空格（左括号后连空格
都不留）不改语义。其他位置的换行（运算符后面、字符串里面、注释里）一律不动，
遇到就整段返回 `nothing`，宁可不并。
"""
function joinspan(src::Src, a::Int, b::Int)
    chars = src.chars
    buf   = Char[]
    k     = a
    while k ≤ b
        c = chars[k]
        if c == '\n' || c == '\r'
            while !isempty(buf) && (buf[end] == ' ' || buf[end] == '\t')
                pop!(buf)
            end
            j = k
            while j ≤ b && chars[j] ∈ (' ', '\t', '\r', '\n')
                j += 1
            end
            p = isempty(buf) ? '(' : buf[end]
            p ∈ (',', ';', '(') || return nothing
            q = j ≤ b ? chars[j] : ')'
            q == '#' && return nothing
            (p == ',' || p == ';') && q ≠ ')' && push!(buf, ' ')
            k = j
            continue
        end
        push!(buf, c)
        k += 1
    end
    return String(buf)
end


"""
    joinwidth(src::Src, open::Int, close::Int, flat::AbstractString)

Return the display width of the line once `open:close` is flattened to `flat`
"""
function joinwidth(src::Src, open::Int, close::Int, flat::AbstractString)
    l1   = locof(src, open)[1]
    l2   = locof(src, close)[1]
    pre  = widths(String(src.chars[src.lines[l1].start:(open - 1)]))
    post = widths(rstrip(String(src.chars[(close + 1):src.lines[l2].stop])))
    return pre + widths(flat) + post
end


#= 结构体的行区间列表 =#
"""
    structspans(src::Src)

Return the line ranges of every struct in the file
"""
function structspans(src::Src)
    return Tuple{Int, Int}[(it.start, it.stop) for it ∈ topitems(src) if it.kind === :struct]
end


"""
    instruct(ranges::Vector{Tuple{Int, Int}}, i::Int)

Test whether line `i` falls inside one of the ranges
"""
function instruct(ranges::Vector{Tuple{Int, Int}}, i::Int)
    for (a, b) ∈ ranges
        a ≤ i ≤ b && return true
    end
    return false
end


#= 行内注释前面原来空了几格（至少一格）：对齐类规则别自己改注释列 =#
"""
    cmtgap(src::Src, i::Int)

Return how many spaces separated the code from its trailing comment, 2 when there is none

注释列归 [`rncmtalign`](@ref) 管：别的规则重建行时照抄原来的间隔，两条才收得住，
不然「赋值对齐」要两格、「注释对齐」要对成一列，来回改永远停不下来。
"""
function cmtgap(src::Src, i::Int)
    ci = src.lcmt[i]
    ci == 0 && return 2
    r = src.lines[i]
    k = ci - 1
    n = 0
    while k ≥ r.start && src.chars[k] == ' '
        n += 1
        k -= 1
    end
    return max(n, 1)
end


#= 把一行的代码部分换掉，保留原来的行内注释 =#
"""
    rebuildline(src::Src, i::Int, body::AbstractString; gap::Int = 2)

Rebuild line `i` from a new code body, its trailing comment kept `gap` spaces away
"""
function rebuildline(src::Src, i::Int, body::AbstractString; gap::Int = 2)
    cmt  = lcomment(src, i)
    core = String(rstrip(body))
    return isempty(cmt) ? core : core * " "^gap * cmt
end


#= 行首缩进（空格串） =#
"""
    leadspace(src::Src, i::Int)

Return the indentation of line `i` as spaces
"""
function leadspace(src::Src, i::Int)
    return " "^indentof(src, i)
end
