# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   函数签名与调用：放得下就一行，放不下才拆；形参尽量带类型
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  只改括号里面的内容，`function name(` 与 `)::T where …` 原样保留；
#  续行缩进 = 「到左括号为止的字符数」，于是每行参数首字符落同一列，
#  拆不拆只看整行宽度：超过 LIMIT（90 列）才拆，放得下就并回一行
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  并回一行只压「逗号 / 分号 / 左括号之后」的换行——那里换行只是排版，
#  运算符后面、字符串里面、注释里的换行一律不动，遇到就不并
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    SIGSPLIT

Hold the id of the rule that keeps a function header on one line or one argument per line
"""
const SIGSPLIT = Symbol("signature-multiline")
"""
    ARGTYPED

Hold the id of the rule that asks every positional argument to carry a type
"""
const ARGTYPED = Symbol("arg-typed")
"""
    CALLONE

Hold the id of the rule that joins a call broken across lines when one line would do
"""
const CALLONE  = Symbol("call-oneline")


"""
    LIMIT

Hold the widest function header or call that may still sit on one line
"""
const LIMIT     = 90


#= `(` 前面是这些词时，那对括号不是函数调用 =#
"""
    NOTCALL

Hold the words that make a `(` a keyword form instead of a call
"""
const NOTCALL = Set{String}(["if", "elseif", "while", "for", "return", "catch", "do", "else", "let"])


#= 这个 `(` 是一次调用 / 构造的开头 =#
"""
    iscallat(src::Src, k::Int)

Test whether the `(` at `k` opens the argument list of a call rather than a keyword form
"""
function iscallat(src::Src, k::Int)
    j = k - 1
    while j ≥ 1 && (src.chars[j] == ' ' || src.chars[j] == '\t')
        j -= 1
    end
    j ≥ 1 || return false
    c = src.chars[j]
    (isdigit(c) || c == ')' || c == ']' || c == '}') && return true
    (isletter(c) || c == '_') || return false
    a = j
    while a ≥ 1 && (isletter(src.chars[a]) || isdigit(src.chars[a]) || src.chars[a] == '_')
        a -= 1
    end
    return !(String(src.chars[(a + 1):j]) ∈ NOTCALL)
end


#= 括号内重建为「一行一个参数、首字符对齐」 =#
"""
    reflowsig(src::Src, open::Int, close::Int, col::Int)

Lay an argument list out one argument per line, every line starting in column `col`
"""
function reflowsig(src::Src, open::Int, close::Int, col::Int)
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


#= 参数多到一行放不下的函数头，拆成一行一个并对齐；放得下的并回一行 =#
"""
    rnsignature(src::Src)

Report a function header whose layout does not match its width, and lay it out again

拆不拆只看整行宽度：超过 `LIMIT` 就一行一个参数，并回一行放得下就并回去，
参数个数不参与判断。
"""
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
        if !single
            #= 已经拆开：并回一行还放得下（≤ LIMIT）就并回去 =#
            want = joinspan(src, open + 1, close - 1)
            isnothing(want) && continue
            joinwidth(src, open, close, "(" * want * ")") ≤ LIMIT || continue
            push!(out, viol(src, SIGSPLIT, open, "签名一行放得下，不必拆行",
                            fix = want, span = (open + 1):(close - 1)))
            continue
        end
        pos, kw = splitargs(src, open, close)
        n = length(pos) + length(kw)
        n == 0 && continue
        #= 只看整行宽度：一行放得下（≤ 90 列）就不拆，参数多也不拆 =#
        textwidth(rline(src, i)) > LIMIT || continue
        col  = open - src.lines[i].start + 1
        want = reflowsig(src, open, close, col)
        isnothing(want) && continue
        #= 只有一个参数时拆行也拆不出换行，改了等于没改，这条不报 =#
        occursin('\n', want) || continue
        push!(out, viol(src, SIGSPLIT, open, "参数每行一个，首字母对齐",
                        fix = want, span = (open + 1):(close - 1)))
    end
    return out
end


#= 跨行写的调用，一行放得下就并回一行 =#
"""
    rncalloneline(src::Src)

Report a call broken across lines that would fit on one line, and join it back

只并「逗号 / 分号 / 左括号之后」的换行，且并完不超过 `LIMIT` 列；定义签名那一对括号
归 `rnsignature` 管，这里整对跳过。
"""
function rncalloneline(src::Src)
    out  = Violation[]
    skip = defparens(src)
    for k ∈ 1:length(src.chars)
        src.code[k] || continue
        src.chars[k] == '(' || continue
        k ∈ skip && continue
        iscallat(src, k) || continue
        close = closeparen(src, k)
        close == 0 && continue
        any(j -> src.chars[j] == '\n', k:close) || continue
        want = joinspan(src, k + 1, close - 1)
        isnothing(want) && continue
        joinwidth(src, k, close, "(" * want * ")") ≤ LIMIT || continue
        push!(out, viol(src, CALLONE, k, "调用一行放得下，不必拆行",
                        fix = want, span = (k + 1):(close - 1)))
    end
    return out
end


#= 位置参数缺类型标注 =#
"""
    rnargtyped(src::Src)

Report a positional argument that carries no type annotation
"""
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
register!(Rule(CALLONE,
               "调用不必拆行",
               "docs/code-style.md § 调用能一行就一行",
               :warn,
               true,
               rncalloneline))
register!(Rule(ARGTYPED,
               "形参带类型",
               "docs/code-style.md § 函数输入尽量有类型",
               :warn,
               false,
               rnargtyped))
