# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   运算符规则：ASCII 转 Unicode、二元运算符两侧留空格
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  规范的原话是「in 用 ∈，<= 用 ≤」，乘方 ^ 要贴紧；
#  带点算子 .+ .<= 是一个整体，空格补在点外面、不拆点；
#  count(==("a"), s) 里的 == 当值用，两侧加空格会 ParseError；
#  @. 是宏名：@ 和 . 不拆，它后面还得空一格；
#  -> 也是整体，只补两侧空格；{} 里的类型参数、
#  运算符当函数名、字典的 => 都整段跳过，不当二元运算查
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const OPASCII = Symbol("operator-ascii")
const OPBIN   = Symbol("space-binary")
const OPFLOAT = Symbol("float-literal")
const OPDOT   = Symbol("macro-dot-space")

"""
    BINOPS

Hold the operators treated as binary, longest first so `===` wins over `==` and `->` over `-`
"""
const BINOPS = ["!==", "===", ">>>", "&&", "||", "=>", "->", "|>", "<|",
                "==", "!=", "<=", ">=", "<<", ">>", "//",
                "∈", "∉", "⊆", "⊂", "∪", "∩", "≠", "≤", "≥", "≈", "≉", "∘", "·", "×", "÷", "≢",
                "+", "-", "*", "/", "\\", "%", "&", "|", "=", "<", ">", "^", "?"]
const UNARYPREV = Set{Char}(collect("([{,;=:+-*/\\^<>&|!?~%@∈≤≥≠≈·×÷→"))

#= 能拼成更长算子的字符：`-->`、`<--` 这种自己定义的运算符整段不碰 =#
const OPCHARS = Set{Char}(collect("+-*/\\^%&|<>=!~?:"))

const UNARYWORD = Set{String}(["return", "in", "if", "elseif", "else", "where", "and", "or",
                               "not", "yield", "local", "global", "const", "for", "while",
                               "do", "begin", "let", "catch", "finally", "quote", "end",
                               "function", "macro", "struct", "true", "false"])
#= 行内所有 ASCII 运算符改写成 Unicode：in → ∈，<= → ≤，>= → ≥ =#


"""
    rnoperatorascii(src::Src)

Report `in`, `!=`, `<=`, `>=` written in ASCII and rewrite them as `∈`, `≠`, `≤`, `≥`
"""
function rnoperatorascii(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        v = mvec(src, i)
        for (a, b, m) ∈ charmatches(r"\bin\b", String(v))
            a > 1 && b < length(v) && v[a - 1] == ' ' && v[b + 1] == ' ' || continue
            ci = src.lines[i].start + a - 1
            push!(out, viol(src, OPASCII, ci, "in 写成 ∈，for 循环与集合判断都一样",
                            fix = "∈", span = ci:(ci + 1)))
        end
        for pat ∈ (r"(?<!!)!=(?!=)", r"(?<![<>])<=", r"(?<![<>])>=")
            for (a, b, m) ∈ charmatches(pat, String(v))
                op  = m
                new = op == "!=" ? "≠" : op == "<=" ? "≤" : "≥"
                ci   = src.lines[i].start + a - 1
                push!(out, viol(src, OPASCII, ci, "$op 写成 $new",
                                fix = new, span = ci:(ci + length(op) - 1)))
            end
        end
    end
    return out
end


"""
    prevword(v::Vector{Char}, from::Int)

Return the word just left of `from`, spaces skipped
"""
function prevword(v::Vector{Char}, from::Int)
    k = from
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    stop = k
    while k ≥ 1 && (isletter(v[k]) || isdigit(v[k]) || v[k] == '_')
        k -= 1
    end
    return k + 1 ≤ stop ? String(v[(k + 1):stop]) : ""
end


"""
    isunary(v::Vector{Char}, a::Int)

Test whether the operator at `a` is unary, so its right side needs no space
"""
function isunary(v::Vector{Char}, a::Int)
    k = a - 1
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    k == 0 && return true
    v[k] ∈ UNARYPREV && return true
    #= 宏名后面跟着的是一个新表达式：`@assert -0.5 <= a` 的负号是一元的 =#
    nameprefix(v, a - 1) && return true
    return prevword(v, a - 1) ∈ UNARYWORD
end


#= 指数里的正负号：1.0e-12、1f-5、0x1p-3、0x1.d2a51f p-6 不能当二元运算符 =#
"""
    inexpo(v::Vector{Char}, a::Int)

Test whether the sign at `a` belongs to an exponent such as `1.0e-12`, `1f-5` or `0x1.8p-3`

十六进制浮点的尾数可以用 a–f 收尾（`0x1.d2a51dbd7194fp-6`），
所以 `p` / `P` 前面认十六进制数字，`e` / `f` 前面认十进制数字。
"""
function inexpo(v::Vector{Char}, a::Int)
    a ≥ 3 || return false
    m = v[a - 1]
    m ∈ ('e', 'E', 'f', 'F', 'p', 'P') || return false
    c = v[a - 2]
    m ∈ ('p', 'P') && return isxdigit(c) || c == '_' || c == ')' || c == ']'
    return isdigit(c) || c == '_'
end


"""
    spacespan(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)

Return the stretch of spaces around an operator, from its left edge to its right edge
"""
function spacespan(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)
    la = a
    while la > 1 && v[la - 1] == ' ' && code[la - 1]
        la -= 1
    end
    rb = b
    while rb < length(v) && v[rb + 1] == ' ' && code[rb + 1]
        rb += 1
    end
    return la, rb
end


"""
    matchop(v::Vector{Char}, i::Int)

Return the binary operator that starts at `i`, the empty string when there is none
"""
function matchop(v::Vector{Char}, i::Int)
    for op ∈ BINOPS
        n = length(op)
        i + n - 1 ≤ length(v) || continue
        ok = true
        for (k, c) ∈ enumerate(op)
            v[i + k - 1] == c || (ok = false; break)
        end
        if ok
            op == "<" && i < length(v) && v[i + 1] == ':' && (ok = false)
            op == ">" && i < length(v) && v[i + 1] == ':' && (ok = false)
            op == "-" && i < length(v) && v[i + 1] == '>' && (ok = false)
            ok && return op
        end
    end
    return ""
end


#= 表达式起始位置上的运算符是「当值用」，左右都不能空 =#
"""
    valuepos(v::Vector{Char}, a::Int)

Test whether the operator stands where a value goes, as in `f(+)` or `map(*, xs)`

这种位置左紧右紧都能编过，补空格反而成了 `count( == ('a'), s)` 那样的 ParseError。
"""
function valuepos(v::Vector{Char}, a::Int)
    k = a - 1
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    k == 0 && return false
    return v[k] ∈ ('(', '[', '{', ',', ';')
end


#= 这一段里还有没有真代码（空行、行尾注释、行首缩进都算没有操作数） =#
"""
    hascode(v::Vector{Char}, code::Vector{Bool}, from::Int, to::Int)

Test whether this stretch still holds real code rather than spaces or a comment
"""
function hascode(v::Vector{Char}, code::Vector{Bool}, from::Int, to::Int)
    for j ∈ from:to
        code[j] && !isspace(v[j]) && return true
    end
    return false
end


#= `+=`、`⊻=`、`∘=` 这类复合赋值：等号是符号的后缀，不是赋值 =#
"""
    sugareq(v::Vector{Char}, a::Int)

Test whether the `=` at `a` is the tail of a compound assignment such as `⊻=` or `.*=`
"""
function sugareq(v::Vector{Char}, a::Int)
    a ≤ 1 && return false
    c = v[a - 1]
    c == ' ' && return false
    return !(isletter(c) || isdigit(c) || c ∈ ('_', ')', ']', '}', '\'', '"', '.'))
end


#= 运算符当函数名：`Base.:*(a, b)`、`∪(a, b)`、`@inline +(a)`、`macro >(x)` 都不是二元运算 =#
"""
    NAMEPREV

Hold the keywords that may stand right before an operator used as a name
"""
const NAMEPREV = Set{String}(["macro", "function"])


"""
    nameprefix(v::Vector{Char}, from::Int)

Test whether the word left of `from` is a macro name or a defining keyword

`@inline +(a::StaticArray)`、`macro >(exs...)` 里的运算符是定义名，
它前面的 `@inline` / `macro` 就是判据。
"""
function nameprefix(v::Vector{Char}, from::Int)
    pw = prevword(v, from)
    isempty(pw) && return false
    pw ∈ NAMEPREV && return true
    k = from
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    k -= length(pw)
    return k ≥ 1 && v[k] == '@'
end


"""
    opname(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)

Test whether the operator is used as a function name, as in `Base.:*`, `∪(a, b)` or `@inline +(a)`
"""
function opname(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)
    b < length(v) && v[b + 1] == '(' || return false
    hascode(v, code, 1, a - 1) || return true          # 行首第一个东西就是它
    k = a - 1
    while k ≥ 1 && v[k] == ' ' && code[k]
        k -= 1
    end
    k ≥ 1 && v[k] == ':' && return true  # Base.:*、Base.:≠
    return nameprefix(v, a - 1)          # @inline +(...)、macro >(...)
end


"""
    opword(v::Vector{Char}, a::Int, b::Int)

Return the last char of the operator name starting at `a`, or `b` when it is a plain operator

Julia 允许运算符后面直接跟下标、上标字母拼成一个名字：`==ₜ(x, y) = …`、`≤ₜ(a, b)`。
把这一串单摘出来解析成 `Symbol` 就说明它是名字，两侧都不该补空格；
`x==y` 摘出来是表达式而不是符号，照旧按二元运算查。
"""
function opword(v::Vector{Char}, a::Int, b::Int)
    k = b
    while k < length(v) && (isletter(v[k + 1]) || isdigit(v[k + 1]) || v[k + 1] == '_')
        k += 1
    end
    k == b && return b
    tok = try
        Meta.parse(String(v[a:k]))
    catch
        return b
    end
    return tok isa Symbol ? k : b
end


#= 花括号里的类型参数：`Dioid{max,+,Int}` 的 + 两侧不空 =#
"""
    typeparam(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)

Test whether the operator sits among type parameters, as in `Dioid{max,+,Int}`
"""
function typeparam(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)
    l = a - 1
    while l ≥ 1 && v[l] == ' ' && code[l]
        l -= 1
    end
    r = b + 1
    while r ≤ length(v) && v[r] == ' ' && code[r]
        r += 1
    end
    (l ≥ 1 && r ≤ length(v)) || return false
    return v[l] ∈ ('{', ',') && v[r] ∈ (',', '}')
end


#= 运算符后面直接收尾（`) ] } , ;`）：它是当值用的，右侧不要求空格 =#
"""
    valuetail(v::Vector{Char}, code::Vector{Bool}, b::Int)

Test whether the operator is followed by `)`, `]`, `}` `,` or `;`, so its right side is a value
"""
function valuetail(v::Vector{Char}, code::Vector{Bool}, b::Int)
    r = b + 1
    while r ≤ length(v) && v[r] == ' ' && code[r]
        r += 1
    end
    r > length(v) && return false
    return v[r] ∈ (')', ']', '}', ',', ';')
end


#= `@.` 是宏名：它后面的点不是广播点，`@` 和 `.` 之间也不能塞空格 =#
"""
    macroddot(v::Vector{Char}, a::Int)

Test whether the operator sits in `@.`, where the dot belongs to the macro name
"""
function macroddot(v::Vector{Char}, a::Int)
    k = a - 1
    while k ≥ 2 && v[k] == ' '
        k -= 1
    end
    return k ≥ 2 && v[k] == '.' && v[k - 1] == '@'
end


#= 运算符前面那个点是小数点而不是广播点：`1.+2`、`2.-3` =#
"""
    floatpoint(v::Vector{Char}, a::Int)

Test whether the dot before the operator ends a float literal, as in `1.+2`
"""
function floatpoint(v::Vector{Char}, a::Int)
    a ≥ 3 || return false
    v[a - 1] == '.' || return false
    isdigit(v[a - 2]) || return false
    k = a - 2
    while k ≥ 1 && isdigit(v[k])
        k -= 1
    end
    return !(k ≥ 1 && v[k] == '.')        # 前面已有一个点，说明这是 1.5.+x 的广播点
end


#= `a .+ b` 里的 `.+` 是一个算子：起点挪到点上，空格补在点外面 =#
"""
    dotop(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)

Return the left edge of a broadcast operator, moving it onto the dot of `.+`

`import Base.*` 这种限定访问里的点不是广播点：点和名字贴着、运算符后面又没操作数，
那就是在取模块里那个运算符，挪到点上会把 `import` 改成语法错。
"""
function dotop(v::Vector{Char}, code::Vector{Bool}, a::Int, b::Int)
    a ≥ 3 || return a
    v[a - 1] == '.' || return a
    code[a - 1] || return a
    v[a - 2] == '@' && return a   # @. 的点和运算符无关
    floatpoint(v, a) && return a  # 1.+2 是浮点字面量后面接加号
    glued = isletter(v[a - 2]) || v[a - 2] ∈ (')', ']', '}')
    tail  = b ≥ length(v) || v[b + 1] ∈ (' ', ',', '(', ')', ']', '}', ';', '=')
    (glued && tail) && return a
    return a - 1
end


#= `:*`、`:?`、`Base.:+` 是引用的符号名，不是二元运算 =#
"""
    quotsym(v::Vector{Char}, a::Int)

Test whether the operator at `a` follows a `:` that quotes it as a symbol
"""
function quotsym(v::Vector{Char}, a::Int)
    k = a - 1
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    k ≥ 1 || return false
    v[k] == ':' || return false
    return !(k ≥ 2 && v[k - 1] == ':')      # `a::T` 里的 :: 不算
end


#= 二元运算符两侧各留空格；^ 反过来要求贴紧 =#
"""
    rnspacebinary(src::Src)

Report binary operators that do not have one space on each side

The rule steps aside where the documents carve an exception: dotted operators keep the
space outside the dot, compound assignments keep their `=`, operators used as values,
type parameters, `=>` pairs, trailing operators and powers are all left alone.
"""
function rnspacebinary(src::Src)
    out = Violation[]
    sq  = insquare(src.chars, src.code)
    for i ∈ 1:length(src.lines)
        v    = mvec(src, i)
        code = [src.code[j] for j ∈ src.lines[i]]
        k    = 1
        while k ≤ length(v)
            op = matchop(v, k)
            if isempty(op)
                k += 1
                continue
            end
            a, b = k, k + length(op) - 1
            if macroddot(v, a)
                k = b + 1
                continue
            end
            # 浮点字面量后面紧跟运算符（1.+2）归 float-literal 管，这里不动
            if floatpoint(v, a)
                k = b + 1
                continue
            end
            #= `:*`、`:?`、`Base.:+` 是引用符号，补空格直接成语法错 =#
            if quotsym(v, a)
                k = b + 1
                continue
            end
            #= 运算符后面还贴着别的运算符字符：`-->`、`<--` 是一个自己定义的算子，
            #  整串一起跳过去，别让后半个 `->` 被单独补空格 =#
            if op ≠ "=" && b < length(v) && v[b + 1] ∈ OPCHARS
                j = b + 1
                while j ≤ length(v) && v[j] ∈ OPCHARS
                    j += 1
                end
                k = j
                continue
            end
            #= 运算符加下标字母是一个名字（`==ₜ(x, y) = …`）：整串当名字跳过 =#
            nm = opword(v, a, b)
            if nm > b
                k = nm + 1
                continue
            end
            #= `:a=>1` 是字典写法，连在一起就让它连着 =#
            if op == "=>"
                k = b + 1
                continue
            end
            #= `x ⊻= y`、`a ∘= b`：等号是复合赋值的后缀，不补空格 =#
            if op == "=" && sugareq(v, a)
                k = b + 1
                continue
            end
            #= 运算符当函数名（Base.:*、∪(a, b)）时左右都不留空格 =#
            if opname(v, code, a, b)
                k = b + 1
                continue
            end
            #= 花括号里的类型参数（Dioid{max,+,Int}）不是二元运算 =#
            if typeparam(v, code, a, b)
                k = b + 1
                continue
            end
            da   = dotop(v, code, a, b)
            if da < a
                a  = da
                op = "." * op
            end
            if valuepos(v, a)
                k = b + 1
                continue
            end
            #= 复合赋值（+=、.*=、&&=）在规范里不归这条管，原样留着 =#
            if b < length(v) && v[b + 1] == '='
                k = b + 2
                continue
            end
            #= 乘方 `^` 不再检测两侧空格：`x^2` 与 `x ^ 2` 都不报 =#
            if op ∈ ("^", ".^")
                k = b + 1
                continue
            end
            if op ∈ ("+", "-", ".+", ".-") && (isunary(v, a) || inexpo(v, a))
                k = b + 1
                continue
            end
            #= 矩阵字面量里 `[a -b]` 的空格是分列用的：左边有空格、右边贴紧，
            #  就是「a 和 -b 两列」，补了右侧空格会把两列并成一列 =#
            if op ∈ ("+", "-") && sq[src.lines[i].start + a - 1] &&
               (a > 1 && v[a - 1] == ' ') && (b == length(v) || v[b + 1] ≠ ' ')
                k = b + 1
                continue
            end
            la, rb = spacespan(v, code, a, b)
            lgap = a - la
            rgap = rb - b
            #= `-> ==(x)(y)`、`count(== ("a"), s)`：运算符后面紧跟着 `(` 而左边还有空格，
            #  它是当值用的函数对象，补空格会把它变成比较运算 =#
            if lgap > 0 && b < length(v) && v[b + 1] == '('
                k = rb + 1
                continue
            end
            if valuetail(v, code, b)
                #= 当值用（`= <)`、`count(<, v)`）：右侧不要求空格；
                   左边真跟 = 粘住了，那也是 `=` 那条自己补空格，这里不重复报 =#
                nothing
            else
                lone = !hascode(v, code, 1, a - 1)
                rone = !hascode(v, code, b + 1, length(v))
                if rone && !lone
                    #= 运算符后面就换行：右边本来就没有操作数，不补行尾空格 =#
                    if lgap == 0
                        ci = src.lines[i].start + la - 1
                        push!(out, viol(src, OPBIN, ci, "续行运算符 $op 前留一个空格",
                                        fix = " $op", span = ci:(ci + rb - la)))
                    end
                elseif lone && !rone
                    if rgap == 0
                        ci = src.lines[i].start + la - 1
                        push!(out, viol(src, OPBIN, ci, "续行运算符 $op 后留一个空格",
                                        fix = "$op ", span = ci:(ci + rb - la)))
                    end
                elseif !lone && !rone && (lgap == 0 || rgap == 0)
                    ci   = src.lines[i].start + la - 1
                    word = op == "=" ? "赋值 / 关键字参数" : "二元运算符"
                    push!(out, viol(src, OPBIN, ci, "$word $op 两侧各留一个空格",
                                    fix = " $op ", span = ci:(ci + rb - la)))
                end
            end
            k = rb + 1
        end
    end
    return out
end


#= 1.+2 这种写法读不出意图：是 1.0 + 2 还是 1 .+ 2 =#
"""
    rnfloatlit(src::Src)

Report a float literal followed straight away by an operator, as in `1.+2`, without fixing it

是 `1.0 + 2` 还是 `1 .+ 2` 只有作者知道，所以这条只告警。
"""
function rnfloatlit(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        v = mvec(src, i)
        k = 1
        while k ≤ length(v)
            op = matchop(v, k)
            if isempty(op)
                k += 1
                continue
            end
            if floatpoint(v, k)
                ci = src.lines[i].start + k - 1
                push!(out, viol(src, OPFLOAT, ci,
                                "浮点字面量后面紧跟 $op 有歧义：要加就写 1.0 + 2，要广播就写 1 .+ 2"))
                k += length(op)
                continue
            end
            k += length(op)
        end
    end
    return out
end


#= `@.a + b` 能编过，但读起来像「宏 @ 后面跟属性访问 .a」：`@.` 后面空一格 =#
"""
    rnmacrospace(src::Src)

Report `@.` glued to its expression and put one space after it
"""
function rnmacrospace(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        v = mvec(src, i)
        for k ∈ 1:(length(v) - 2)
            v[k] == '@' && v[k + 1] == '.' || continue
            v[k + 2] == ' ' && continue
            ci = src.lines[i].start + k + 1
            push!(out, viol(src, OPDOT, ci, "`@.` 与其后的表达式之间空一格",
                            fix = " ", span = ci:(ci - 1)))
        end
    end
    return out
end


register!(Rule(OPASCII,
               "数学符号进代码",
               "docs/code-style.md § 数学符号直接进代码",
               :error,
               true,
               rnoperatorascii))
register!(Rule(OPBIN, "二元运算符空格", "docs/code-style.md § 空格", :error, true, rnspacebinary))
register!(Rule(OPDOT,
               "宏名 @. 后空一格",
               "docs/code-style.md § 运算符的边界情况",
               :error,
               true,
               rnmacrospace))
register!(Rule(OPFLOAT,
               "浮点字面量歧义",
               "docs/code-style.md § 运算符的边界情况",
               :warn,
               false,
               rnfloatlit))
