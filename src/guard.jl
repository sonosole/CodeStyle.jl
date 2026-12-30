# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   自检护栏：改完再解析一遍，语法树变了就撤回这条规则的改动
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  纯排版规则只许挪空白，改完的语法树必须与改之前一模一样；
#  有意改语义表示的几条（`!=`→`≠`、`x === nothing`→`isnothing(x)`、
#  关键字参数简写、docstring 三条）列进 `SEMANTIC`，不比这一条
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  比的是 `Meta.parseall` 的结果，逐层剔掉 `LineNumberNode`
#  （改空白当然会动行号）；文本本来就解析不干净时整条放弃，不误报
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    GUARD

Hold the id of the rule that reports a fix withdrawn by the syntax-tree guard
"""
const GUARD = Symbol("autofix-guard")

"""
    SYNTAX

Hold the id of the rule that reports a file whose own syntax does not parse
"""
const SYNTAX = Symbol("syntax-error")


"""
    SEMANTIC

Hold the ids of rules that are allowed to change how the tree reads

这六条不是改排版：`operator-ascii` 把 `!=` 换成别名 `≠`（Symbol 不同）、
`nothing-compare` 换成 `isnothing(x)`、`kwarg-shorthand` 删掉 `= name`、
`docstring-*` 三条动的是字符串内容与挂载位置——值等价，但不是同一棵树。
"""
const SEMANTIC = Set{Symbol}([Symbol("operator-ascii"),
                              Symbol("nothing-compare"),
                              Symbol("kwarg-shorthand"),
                              Symbol("docstring-indent"),
                              Symbol("docstring-period"),
                              Symbol("docstring-attach")])


#= 树里只要有一处解析报错，这棵树就不能拿来比 =#
"""
    hasparseerr(x::Any)

Test whether a tree carries a parse error or an incomplete expression
"""
hasparseerr(x::Any) = false


"""
    hasparseerr(ex::Expr)

Test whether an `Expr` carries a parse error anywhere inside it
"""
function hasparseerr(ex::Expr)
    (ex.head === :error || ex.head === :incomplete) && return true
    return any(hasparseerr, ex.args)
end


"""
    astof(text::AbstractString)

Return the tree of one text, or `nothing` when the text does not parse cleanly
"""
function astof(text::AbstractString)
    ex = Meta.parseall(text)
    hasparseerr(ex) && return nothing
    return ex
end


"""
    sameast(a, b)

Test whether two parse results carry the same tree, line information ignored
"""
sameast(a::Any, b::Any) = isequal(a, b)


"""
    sameast(a::Expr, b::Expr)

Test whether two `Expr` carry the same head and the same arguments, line nodes ignored
"""
function sameast(a::Expr, b::Expr)
    a.head === b.head || return false
    la = Any[x for x ∈ a.args if !(x isa LineNumberNode)]
    lb = Any[x for x ∈ b.args if !(x isa LineNumberNode)]
    length(la) == length(lb) || return false
    return all(sameast(x, y) for (x, y) ∈ zip(la, lb))
end


sameast(a::Expr, b::Any) = false
sameast(a::Any, b::Expr) = false


#= 报错节点自带一条说明，摘成一行给用户看 =#
"""
    shortmsg(e::Any)

Return a one-line reason out of one parse-error payload

`Meta.parseall` 的报错节点里塞的是 `Base.Meta.ParseError`（1.10 起）或纯字符串（更早），
前者把整段源码和画好的箭头一起印出来，直接 `string` 会吐出一大坨；
这里优先取具体诊断（`Expected \`end\``），取不到再从图里最后一行挖。
"""
function shortmsg(e::Any)
    if hasproperty(e, :detail)
        d = getproperty(e, :detail)
        for f ∈ fieldnames(typeof(d))
            v = getfield(d, f)
            v isa AbstractVector || continue
            for x ∈ v
                hasproperty(x, :message) && return strip(string(getproperty(x, :message)))
            end
        end
    end
    s = hasproperty(e, :msg) ? string(getproperty(e, :msg)) : string(e)
    for l ∈ split(s, '\n')
        k = findfirst("── ", l)
        isnothing(k) || return strip(l[(last(k) + 1):end])
    end
    return strip(first(split(s, '\n')))
end


"""
    errmsg(ex::Expr)

Return the message carried by one `:error` or `:incomplete` node
"""
errmsg(ex::Expr) = isempty(ex.args) ? "解析不了" : shortmsg(ex.args[1])


"""
    firsterr(x::Any, ln::Int)

Return the line and message of the first `:error` node inside `x`, `nothing` when there is none

行号跟着最近的 `LineNumberNode` 走：`Meta.parseall` 把报错节点挂在它所在的那个块里，
块内最后一个行号就是出错的那一行。
"""
function firsterr(x::Any, ln::Int)
    x isa Expr || return nothing
    (x.head === :error || x.head === :incomplete) && return (ln, errmsg(x))
    cur = ln
    for a ∈ x.args
        if a isa LineNumberNode
            cur = max(a.line, 1)
            continue
        end
        got = firsterr(a, cur)
        isnothing(got) || return got
    end
    return nothing
end


"""
    parsefail(text::AbstractString)

Return the line and message of the first place `text` fails to parse, `nothing` when it parses cleanly
"""
function parsefail(text::AbstractString)
    ex = try
        Meta.parseall(text)
    catch e
        return (1, sprint(showerror, e))
    end
    hasparseerr(ex) || return nothing
    got = firsterr(ex, 1)
    return isnothing(got) ? (1, "解析不了") : got
end


#= 解析不干净时唯一的一条报告：指到第一处报错行，一个字节都不改 =#
"""
    synviol(file::AbstractString, text::AbstractString)

Return the single `syntax-error` violation for text that fails to parse, `Violation[]` when it parses
"""
function synviol(file::AbstractString, text::AbstractString)
    bad = parsefail(text)
    isnothing(bad) && return Violation[]
    return [Violation(SYNTAX, String(file), bad[1], 1,
                      "第 $(bad[1]) 行附近解析不了（$(bad[2])）；整份文件不改，请先修好语法",
                      nothing, bad[1]:(bad[1] - 1))]
end


#= 这条规则自己不出活：它只在别的规则把语法树改坏时由修复循环报出来 =#
"""
    rnnever(src::Src)

Return no violation: the guard rule only reports through the fix loop
"""
rnnever(src::Src) = Violation[]


register!(Rule(GUARD,
               "自动修正自检",
               "docs/rules.md § 怎么保证不改坏别人的代码",
               :error,
               false,
               rnnever))
register!(Rule(SYNTAX,
               "解析不了的文件",
               "docs/rules.md § 解析不了的文件整份不改",
               :error,
               false,
               rnnever))
