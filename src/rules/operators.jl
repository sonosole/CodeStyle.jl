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

const BINOPS = ["!==", "===", ">>>", "&&", "||", "=>", "->", "|>", "<|",
                "==", "!=", "<=", ">=", "<<", ">>",
                "∈", "∉", "⊆", "⊂", "∪", "∩", "≠", "≤", "≥", "≈", "≉", "∘", "·", "×", "÷", "≢",
                "+", "-", "*", "/", "\\", "%", "&", "|", "=", "<", ">", "^", "?"]

const UNARYPREV = Set{Char}(collect("([{,;=:+-*/\\^<>&|!?~%@∈≤≥≠≈·×÷→"))

const UNARYWORD = Set{String}(["return", "in", "if", "elseif", "else", "where", "and", "or",
                               "not", "yield", "local", "global", "const", "for", "while",
                               "do", "begin", "let", "catch", "finally", "quote", "end",
                               "function", "macro", "struct", "true", "false"])


#= 行内所有 ASCII 运算符改写成 Unicode：in → ∈，<= → ≤，>= → ≥ =#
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


function isunary(v::Vector{Char}, a::Int)
    k = a - 1
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    k == 0 && return true
    v[k] ∈ UNARYPREV && return true
    return prevword(v, a - 1) ∈ UNARYWORD
end


#= 指数里的正负号：1.0e-12、0x1p-3 不能当二元运算符 =#
function inexpo(v::Vector{Char}, a::Int)
    a ≥ 3 || return false
    v[a - 1] ∈ ('e', 'E', 'f', 'F', 'p', 'P') || return false
    return isdigit(v[a - 2]) || v[a - 2] == '_'
end


function spacespan(v::Vector{Char},
                   code::Vector{Bool},
                   a::Int,
                   b::Int)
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
function valuepos(v::Vector{Char}, a::Int)
    k = a - 1
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    k == 0 && return false
    return v[k] ∈ ('(', '[', '{', ',', ';')
end


#= 这一段里还有没有真代码（空行、行尾注释、行首缩进都算没有操作数） =#
function hascode(v::Vector{Char},
                 code::Vector{Bool},
                 from::Int,
                 to::Int)
    for j ∈ from:to
        code[j] && !isspace(v[j]) && return true
    end
    return false
end


#= `+=`、`⊻=`、`∘=` 这类复合赋值：等号是符号的后缀，不是赋值 =#
function sugareq(v::Vector{Char}, a::Int)
    a ≤ 1 && return false
    c = v[a - 1]
    c == ' ' && return false
    return !(isletter(c) || isdigit(c) || c ∈ ('_', ')', ']', '}', '\'', '"', '.'))
end


#= 运算符当函数名：`Base.:*(a, b)`、`∪(a, b)`、行首的 `*(a, b)` 都不是二元运算 =#
function opname(v::Vector{Char},
                code::Vector{Bool},
                a::Int,
                b::Int)
    b < length(v) && v[b + 1] == '(' || return false
    hascode(v, code, 1, a - 1) || return true          # 行首第一个东西就是它
    k = a - 1
    while k ≥ 1 && v[k] == ' ' && code[k]
        k -= 1
    end
    return k ≥ 1 && v[k] == ':'                        # Base.:*、Base.:≠
end


#= 花括号里的类型参数：`Dioid{max,+,Int}` 的 + 两侧不空 =#
function typeparam(v::Vector{Char},
                   code::Vector{Bool},
                   a::Int,
                   b::Int)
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
function valuetail(v::Vector{Char},
                   code::Vector{Bool},
                   b::Int)
    r = b + 1
    while r ≤ length(v) && v[r] == ' ' && code[r]
        r += 1
    end
    r > length(v) && return false
    return v[r] ∈ (')', ']', '}', ',', ';')
end


#= `@.` 是宏名：它后面的点不是广播点，`@` 和 `.` 之间也不能塞空格 =#
function macroddot(v::Vector{Char}, a::Int)
    k = a - 1
    while k ≥ 2 && v[k] == ' '
        k -= 1
    end
    return k ≥ 2 && v[k] == '.' && v[k - 1] == '@'
end


#= 运算符前面那个点是小数点而不是广播点：`1.+2`、`2.-3` =#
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
function dotop(v::Vector{Char}, code::Vector{Bool}, a::Int)
    a ≥ 3 || return a
    v[a - 1] == '.' || return a
    code[a - 1] || return a
    v[a - 2] == '@' && return a   # @. 的点和运算符无关
    floatpoint(v, a) && return a  # 1.+2 是浮点字面量后面接加号
    return a - 1
end


#= 二元运算符两侧各留空格；^ 反过来要求贴紧 =#
function rnspacebinary(src::Src)
    out = Violation[]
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
            da   = dotop(v, code, a)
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
            la, rb = spacespan(v, code, a, b)
            lgap = a - la
            rgap = rb - b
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
