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
