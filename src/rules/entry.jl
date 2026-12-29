# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   模块入口：include 后紧跟 export、入口文件只 include + export
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  入口文件里的算法实现等于把分类信息藏起来，所以这条只针对
#  「文件自身含 module」的那一个文件；其余文件随便定义什么。
#  这两条都只报不改：export 的名字得人来定，搬代码更不该由工具做
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const INCEXP  = Symbol("include-export")
const MODNAME = Symbol("module-name")
const LINEWID = Symbol("line-width")
"""
    WIDTHLIM

Hold the maximum line width in columns
"""
const WIDTHLIM = 120


"""
    entryfile(src::Src)

Return the module item when the file declares a module, `nothing` otherwise
"""
function entryfile(src::Src)
    mod = findfirst(it -> it.kind === :module, topitems(src))
    return isnothing(mod) ? nothing : topitems(src)[mod]
end


"""
    rnincarexport(src::Src)

Report an `include` that is not followed by its `export` or by an inner-usage note
"""
function rnincarexport(src::Src)
    out = Violation[]
    ent = entryfile(src)
    isnothing(ent) && return out
    n    = length(src.lines)
    for i ∈ 1:n
        occursin(r"^\s*include\s*\(", mline(src, i)) || continue
        j = i
        while j < n && isblank(src, j + 1)
            j += 1
        end
        j < n || continue
        nxt = lstrip(mline(src, j + 1))
        raw = lstrip(rline(src, j + 1))
        (startswith(nxt, "export") || startswith(raw, "#")) && continue
        innerusage(src, i) && continue
        push!(out, viol(src, INCEXP, src.lines[i].start,
                        "include 之后紧跟该文件的 export（或一句内部使用说明）"))
    end
    return out
end


#= 往回找：夹在 include 与注释之间的那句「inner usage only 🩲」 =#
"""
    innerusage(src::Src, i::Int)

Test whether the `include` on line `i` is introduced by an inner-usage note
"""
function innerusage(src::Src, i::Int)
    k = i - 1
    while k ≥ 1
        raw = lstrip(rline(src, k))
        occursin("inner usage", raw) && return true
        (isblank(src, k) || startswith(raw, "#") || startswith(lstrip(mline(src, k)), "include") ||
         occursin(r"^\s*include\s*\(", mline(src, k))) || return false
        k -= 1
    end
    return false
end


"""
    rnmodname(src::Src)

Report an entry file whose name differs from the module it declares
"""
function rnmodname(src::Src)
    out = Violation[]
    ent = entryfile(src)
    isnothing(ent) && return out
    want = ent.name * ".jl"
    basename(src.path) == want && return out
    return [viol(src, MODNAME, src.lines[ent.anchor].start, "入口文件名应与模块同名：$want")]
end


"""
    rnlinewidth(src::Src)

Report a line wider than `WIDTHLIM` columns, without folding it

自动折行会重排作者的表达式，改动一旦出错就编不过，所以这条只报不改。
"""
function rnlinewidth(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        w = textwidth(rline(src, i))
        w ≤ WIDTHLIM && continue
        push!(out, viol(src, LINEWID, src.lines[i].start, "整行不超过 $WIDTHLIM 列，现在 $w 列"))
    end
    return out
end


register!(Rule(INCEXP,
               "include 与 export 成对",
               "docs/code-style.md § include 与 export 成对且就近",
               :warn,
               false,
               rnincarexport))
register!(Rule(MODNAME,
               "入口文件同名",
               "docs/code-style.md § 一个文件一个主算法",
               :warn,
               false,
               rnmodname))
register!(Rule(LINEWID,
               "行宽上限",
               "docs/code-style.md § 排版对齐",
               :info,
               false,
               rnlinewidth))
