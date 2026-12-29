# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   关键字参数简写：`f(x; a = a)` 只留关键字
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  Julia 1.5 起支持「隐式关键字参数」：分号后的裸标识符
#  即「名字一样、值取这个变量」，如 `f(x; a, b)`。
#  只在分号之后认：`f(x, a = a)` 缩成 `f(x, a)` 会变成
#  位置参数；定义里的 `f(; a = a)` 是默认值，缩了变必填。
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const KWARGSUGAR = Symbol("kwarg-shorthand")

const SHORTARG = r"^([\p{L}_][\p{L}\p{N}_!]*)\s*=\s*([\p{L}_][\p{L}\p{N}_!]*)$"


"""
    defparens(src::Src)

Collect the opening parenthesis of every definition signature
"""
function defparens(src::Src)
    out = Set{Int}()
    for it ∈ finddefs(src)
        ps = parenspan(src, it.anchor)
        isnothing(ps) || push!(out, ps[1])
    end
    return out
end


"""
    itemspan(chars::Vector{Char}, a::Int, b::Int)

Return the name and the character range of an argument that reads `name = name`

`a:b` 是这个参数的字符区间（两侧空白可以带进来），不是 `name = name` 就返回 `nothing`。
"""
function itemspan(chars::Vector{Char}, a::Int, b::Int)
    b < a && return nothing
    text = String(chars[a:b])
    m    = match(SHORTARG, strip(text))
    m === nothing && return nothing
    name = String(m.captures[1])
    name == String(m.captures[2]) || return nothing
    lead = a + (length(text) - length(lstrip(text)))
    return name, lead:(lead + length(strip(text)) - 1)
end


#= 一个参数到头了：是 `name = name` 就记一条 =#
function addshort!(out::Vector{Violation},
                   src::Src,
                   skip::Set{Int},
                   opens::Vector{Int},
                   kws::Vector{Bool},
                   ist::Vector{Int},
                   lvl::Int,
                   lastci::Int)
    kws[lvl] || return nothing
    opens[lvl] ∈ skip && return nothing
    got = itemspan(src.chars, ist[lvl], lastci)
    isnothing(got) && return nothing
    name, sp = got
    push!(out, viol(src, KWARGSUGAR, first(sp),
                    "关键字参数与变量同名时只写关键字：$name",
                    fix = name, span = sp))
    return nothing
end


"""
    rnkwargshorthand(src::Src)

Report a keyword argument passed as `name = name` and keep only the name

按括号层级走一遍字符，遇到 `;` 就把这一层的参数全算作关键字参数，此后每个
`,` 分出来的一段都试一次 `name = name`；定义签名那一对括号整个跳过。
"""
function rnkwargshorthand(src::Src)
    out   = Violation[]
    skip  = defparens(src)
    opens = Int[]
    kws   = Bool[]
    ist   = Int[]
    chars = src.chars
    n     = length(chars)
    k     = 1
    while k ≤ n
        if src.code[k]
            c = chars[k]
            if c == '('
                push!(opens, k)
                push!(kws, false)
                push!(ist, k + 1)
            elseif c == ')'
                if !isempty(opens)
                    addshort!(out, src, skip, opens, kws, ist, length(opens), k - 1)
                    pop!(opens)
                    pop!(kws)
                    pop!(ist)
                end
            elseif c == ';' && !isempty(opens)
                kws[end] = true
                ist[end] = k + 1
            elseif c == ',' && !isempty(opens) && kws[end]
                addshort!(out, src, skip, opens, kws, ist, length(opens), k - 1)
                ist[end] = k + 1
            end
        end
        k += 1
    end
    return out
end


register!(Rule(KWARGSUGAR,
               "关键字参数简写",
               "docs/code-style.md § 关键字参数简写",
               :error,
               true,
               rnkwargshorthand))
