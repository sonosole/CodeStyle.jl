# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   与 nothing 比较：名字超过一个字符就用 isnothing(x)
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  x === nothing 里 x 只有一个字符时保持原样——名字本身已够短，
#  再套一层函数只是多读几个字；名字一长，=== nothing 就把注意力
#  从「判空」拽到「比较」上，这时 isnothing 才划算。
#  === 与 !== 都算比较；左边、右边哪边是 nothing 都认。
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const NOTHCMP = Symbol("nothing-compare")
"""
    NOTHLIT

Hold the literal `nothing`, the comparator this rule is about
"""
const NOTHLIT = "nothing"


#= 从闭括号位置往回找配对的左括号 =#
"""
    matchopen(v::Vector{Char}, q::Int)

Return the bracket that closes at `q`
"""
function matchopen(v::Vector{Char}, q::Int)
    dep = 0
    for k ∈ q:-1:1
        c = v[k]
        if c ∈ (')', ']', '}')
            dep += 1
        elseif c ∈ ('(', '[', '{')
            dep -= 1
            dep == 0 && return k
        end
    end
    return 0
end


#= 从开括号位置往后找配对的右括号 =#
"""
    matchpair(v::Vector{Char}, p::Int)

Return the bracket matching the opening bracket at `p`
"""
function matchpair(v::Vector{Char}, p::Int)
    dep = 0
    for k ∈ p:length(v)
        c = v[k]
        if c ∈ ('(', '[', '{')
            dep += 1
        elseif c ∈ (')', ']', '}')
            dep -= 1
            dep == 0 && return k
        end
    end
    return 0
end


#= 标识符里允许出现的字符：字母数字、下划线、点、感叹号 =#
"""
    identchar(c::Char)

Test whether `c` may appear in an identifier or a module prefix
"""
function identchar(c::Char)
    return isletter(c) || isnumeric(c) || c == '_' || c == '.' || c == '!'
end


#= 运算符左侧的操作数区间（含函数调用、索引、模块前缀） =#
"""
    leftoperand(v::Vector{Char}, k::Int)

Return the range of the operand left of `k`, calls and indices included
"""
function leftoperand(v::Vector{Char}, k::Int)
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    k < 1 && return 0, 0
    if v[k] ∈ (')', ']')
        p = matchopen(v, k)
        p == 0 && return 0, 0
        s = p
        while s ≥ 2 && identchar(v[s - 1])
            s -= 1
        end
        return s, k
    end
    e = k
    while k ≥ 1 && identchar(v[k])
        k -= 1
    end
    return k + 1, e
end


#= 运算符右侧的操作数区间 =#
"""
    rightoperand(v::Vector{Char}, k::Int)

Return the range of the operand right of `k`
"""
function rightoperand(v::Vector{Char}, k::Int)
    while k ≤ length(v) && v[k] == ' '
        k += 1
    end
    k > length(v) && return 0, 0
    if v[k] ∈ ('(', '[')
        q = matchpair(v, k)
        q == 0 && return 0, 0
        return k, q
    end
    s = k
    while k ≤ length(v) && identchar(v[k])
        k += 1
    end
    return s, k - 1
end


"""
    rnnothingcmp(src::Src)

Report `x === nothing` on a name longer than one character and rewrite it as `isnothing(x)`

单字符名字保持原样：`x === nothing` 已经够短，再套一层只是多读几个字。
"""
function rnnothingcmp(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        v  = mvec(src, i)
        ov = ovec(src, i)
        s  = String(v)
        for m ∈ eachmatch(r"===|!==", s)
            a   = charcol(s, m.offset)
            b   = a + length(m.match) - 1
            neg = startswith(m.match, "!")
            la, lb = leftoperand(v, a - 1)
            ra, rb = rightoperand(v, b + 1)
            (la == 0 || ra == 0) && continue
            lw = strip(String(v[la:lb]))
            rw = strip(String(v[ra:rb]))
            if lw == NOTHLIT
                var = strip(String(ov[ra:rb]))
            elseif rw == NOTHLIT
                var = strip(String(ov[la:lb]))
            else
                continue
            end
            isempty(var) && continue
            length(var) == 1 && continue                    # 单字符保持原样
            core = neg ? "!isnothing($var)" : "isnothing($var)"
            ci   = src.lines[i].start + la - 1
            push!(out, viol(src, NOTHCMP, ci, "判空用 $(core)，不要拿 $(var) 和 nothing 比",
                            fix = core, span = ci:(src.lines[i].start + rb - 1)))
        end
    end
    return out
end


register!(Rule(NOTHCMP, "判空用 isnothing", "docs/code-style.md § 与 nothing 比较",
               :warn, true, rnnothingcmp))
