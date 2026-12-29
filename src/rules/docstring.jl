# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   docstring：签名行缩进四个空格，一句话摘要句末不加句号
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  文档串在视图里被掩码成空格，所以这两条规则直接读原文行；
#  摘要行的判据是「签名之后第一行缩进小于 6 的非空行」，
#  签名自身换行产生的续行缩进一步以上，不会被误当成摘要
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const DOCINDENT = Symbol("docstring-indent")
const DOCPERIOD = Symbol("docstring-period")

const DOCSIGN = r"^[\p{L}_][\p{L}\p{N}_!]*\s*[\(\{]"

#= 摘要行的这些开头是列表 / 引用 / 代码，不是一句话摘要 =#
const QUIETHEAD = ("#", "!", "`", ">", "-", "+", "*", "1", "2", "3")


#= 这一行是否有「三引号」，且在注释之前（注释里的三引号不参与配对） =#
"""
    fenceat(line::AbstractString)

Test whether a line carries a triple quote outside a comment
"""
function fenceat(line::AbstractString)
    k = findfirst("\"\"\"", line)
    isnothing(k) && return false
    h = findfirst('#', line)
    return isnothing(h) || first(k) < first(h)
end


#= docstring 块的行区间（含首尾三引号行） =#
"""
    docblocks(src::Src)

Return the line ranges of every docstring block

三引号成对出现：一行只要带三引号就参与配对，配上之后就跳到它的收尾行之后。
这样才能把「赋值块串」的收尾行认成收尾而不是开头——否则那个收尾行会被当成
新 docstring 的开头，一路配到文件末尾。
"""
function docblocks(src::Src)
    out = Tuple{Int, Int}[]
    i   = 1
    n   = length(src.lines)
    while i ≤ n
        line = rline(src, i)
        if fenceat(line)
            j     = docclose(src, i)
            stmt  = lstrip(line)
            alone = startswith(stmt, "\"\"\"") && !startswith(stmt, "\"\"\"\"\"\"")
            alone && push!(out, (i, j))
            i = j + 1
            continue
        end
        i += 1
    end
    return out
end


"""
    lindent(src::Src, i::Int)

Return the indentation width of line `i`
"""
function lindent(src::Src, i::Int)
    s = rline(src, i)
    return length(s) - length(lstrip(s))
end


#= 签名行：块内第一个非空行，且长得像 `name(args)` =#
"""
    sigline(src::Src, a::Int, b::Int)

Return the signature line of a docstring, 0 when the block carries none
"""
function sigline(src::Src, a::Int, b::Int)
    for i ∈ (a + 1):(b - 1)
        isblank(src, i) && continue
        return occursin(DOCSIGN, lstrip(rline(src, i))) ? i : 0
    end
    return 0
end


"""
    rndocindent(src::Src)

Report a docstring signature not indented by four spaces
"""
function rndocindent(src::Src)
    out = Violation[]
    for (a, b) ∈ docblocks(src)
        s = sigline(src, a, b)
        s == 0 && continue
        ind = lindent(src, s)
        ind == 4 && continue
        body = rstrip(lstrip(rline(src, s)))
        r    = src.lines[s]
        push!(out, viol(src, DOCINDENT, r.start, "docstring 签名行缩进四个空格",
                        fix = "    " * body, span = r.start:r.stop))
    end
    return out
end


"""
    rndocperiod(src::Src)

Report a one-sentence summary that ends with a full stop

摘要是一句话祈使句，句末的句号反而把它读成一段话的开头。
"""
function rndocperiod(src::Src)
    out = Violation[]
    for (a, b) ∈ docblocks(src)
        s = sigline(src, a, b)
        s == 0 && continue
        k = s + 1
        while k ≤ b - 1 && (isblank(src, k) || lindent(src, k) ≥ 4)
            k += 1
        end
        k ≤ b - 1 || continue
        line = rstrip(rline(src, k))
        isempty(line) && continue
        head = String(lstrip(line))
        any(p -> startswith(head, p), QUIETHEAD) && continue
        if endswith(line, ".") || endswith(line, "。")
            r = src.lines[k]
            push!(out, viol(src, DOCPERIOD, r.stop, "一句话摘要句末不加句号",
                            fix = "", span = r.stop:r.stop))
        end
    end
    return out
end


register!(Rule(DOCINDENT,
               "docstring 签名缩进",
               "docs/code-style.md § Docstring 规范",
               :error,
               true,
               rndocindent))
register!(Rule(DOCPERIOD,
               "摘要不加句号",
               "docs/code-style.md § Docstring 规范",
               :warn,
               true,
               rndocperiod))
