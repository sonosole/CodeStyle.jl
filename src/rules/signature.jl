# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   函数签名：参数多的一行一个、首字母对齐；形参尽量带类型
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  只改括号里面的内容，`function name(` 与 `)::T where …` 原样保留；
#  续行缩进 = 「到左括号为止的字符数」，于是每行参数首字符落同一列，
#  拆不拆只看整行宽度：超过 LIMIT（90 列）才拆，参数个数不参与判断
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const SIGSPLIT = Symbol("signature-multiline")
const ARGTYPED = Symbol("arg-typed")

const LIMIT     = 90


#= 括号内重建为「一行一个参数、首字符对齐」 =#
function reflowsig(src::Src,
                   open::Int,
                   close::Int,
                   col::Int)
    pos, kw = splitargs(src, open, close)
    isempty(pos) && isempty(kw) && return nothing
    parts = String[]
    for (k, a) ∈ enumerate(pos)
        tail = k == length(pos) ? (isempty(kw) ? "" : ";") : ","
        push!(parts, a * tail)
    end
    if isempty(pos)
        push!(parts, ";")
    end
    for (k, a) ∈ enumerate(kw)
        push!(parts, a * (k == length(kw) ? "" : ","))
    end
    pad = " "^col
    return join(parts, nl(src) * pad)
end


#= 参数多到一行放不下的函数头，拆成一行一个并对齐 =#
function rnsignature(src::Src)
    out = Violation[]
    for it ∈ finddefs(src)
        it.kind === :function || continue
        i = it.anchor
        startswith(lstrip(mline(src, i)), "function") || continue
        ps = parenspan(src, i)
        isnothing(ps) && continue
        open, close = ps
        single = !any(j -> src.chars[j] == '\n', open:close)
        single || continue
        pos, kw = splitargs(src, open, close)
        n = length(pos) + length(kw)
        n == 0 && continue
        #= 只看整行宽度：一行放得下（≤ 90 列）就不拆，参数多也不拆 =#
        textwidth(rline(src, i)) > LIMIT || continue
        col  = open - src.lines[i].start + 1
        want = reflowsig(src, open, close, col)
        isnothing(want) && continue
        push!(out, viol(src, SIGSPLIT, open, "参数每行一个，首字母对齐",
                        fix = want, span = (open + 1):(close - 1)))
    end
    return out
end


#= 位置参数缺类型标注 =#
function rnargtyped(src::Src)
    out = Violation[]
    for it ∈ finddefs(src)
        it.kind === :function || continue
        ps = parenspan(src, it.anchor)
        isnothing(ps) && continue
        pos, _ = splitargs(src, ps[1], ps[2])
        for a ∈ pos
            occursin("::", a) && continue
            name = strip(replace(a, r"\.\.\..*$" => ""))
            isempty(name) && continue
            occursin(r"^[\p{L}_][\p{L}\p{N}_!]*$", name) || continue
            r = src.lines[it.anchor]
            push!(out, viol(src, ARGTYPED, r.start, "形参 $name 缺类型标注，写成 $name::T"))
        end
    end
    return out
end


register!(Rule(SIGSPLIT,
               "签名一行一参",
               "docs/code-style.md § 函数参数很多的",
               :error,
               true,
               rnsignature))
register!(Rule(ARGTYPED,
               "形参带类型",
               "docs/code-style.md § 函数输入尽量有类型",
               :warn,
               false,
               rnargtyped))
