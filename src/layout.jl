# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   版面视图：括号深度、续行判定、结构体区间、行内列号
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  缩进对齐类的规则统统要跳过「续行」，否则拆开的签名、
#  多行字面量会被当成缩进错误；这里一次算好，规则只管用
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const CONTTAIL = Set{Char}(collect("=,+-*/&|∈≤≥≠≈·×÷([{:∘"))


#= 每行行首的括号深度（本行尚未计入） =#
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


function tailchar(v::Vector{Char})
    for k ∈ length(v):-1:1
        v[k] == ' ' && continue
        return v[k]
    end
    return ' '
end


#= 续行：行首还在括号里，或上一行以逗号 / 运算符收尾 =#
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
function dispcol(code::String, ci::Int)
    n = clamp(ci - 1, 0, length(code))
    return n == 0 ? 1 : textwidth(first(code, n)) + 1
end


#= 结构体的行区间列表 =#
function structspans(src::Src)
    return Tuple{Int, Int}[(it.start, it.stop) for it ∈ topitems(src) if it.kind === :struct]
end


function instruct(ranges::Vector{Tuple{Int, Int}}, i::Int)
    for (a, b) ∈ ranges
        a ≤ i ≤ b && return true
    end
    return false
end


#= 把一行的代码部分换掉，保留原来的行内注释 =#
function rebuildline(src::Src, i::Int, body::AbstractString)
    cmt  = lcomment(src, i)
    core = String(rstrip(body))
    return isempty(cmt) ? core : core * "  " * cmt
end


#= 行首缩进（空格串） =#
function leadspace(src::Src, i::Int)
    return " "^indentof(src, i)
end
