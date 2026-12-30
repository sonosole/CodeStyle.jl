# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   空格规则：调用与索引贴紧、关键字后留空格、类型注解两边贴紧
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  规范原文：函数调用、索引不加空格（addarc(T, ...)、E[q]）；
#  结构体字段的 :: 反过来要留空格，那一条归 struct-align 管，
#  所以这里的类型注解规则跳过结构体块内部
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const SPCALL  = Symbol("space-call")
const SPKEYW  = Symbol("space-keyword")
const SPANN   = Symbol("typeanno-space")

const KEYWORDS = Set{String}(["if", "elseif", "else", "while", "for", "function", "macro",
                              "return", "where", "in", "begin", "let", "do", "try", "catch",
                              "finally", "quote", "struct", "module", "baremodule", "abstract",
                              "primitive", "mutable", "const", "local", "global", "using",
                              "import", "export", "include", "end", "true", "false", "break",
                              "continue"])
#= 中缀写法的 `x isa (T)` 不是调用，删掉空格就成了 `isa(x, T)` 那个三参数意思；
#  但它又能正常当函数用（`isa(x, T)`），所以不进 KEYWORDS，只在调用这条里让开 =#
const INFIXWORDS = Set{String}(["isa"])
#= `in` 不在里面：它既是关键字也是函数，`in(x, s)`、`in (key, v) = …` 都是正常写法 =#
const KWPREFIX = Set{String}(["if", "elseif", "while", "for", "return", "let", "do", "catch",
                              "where", "and", "or", "not"])
#= 词法上的标识符：字母/数字/_/!，允许 Unicode =#


"""
    wordat(v::Vector{Char}, k::Int)

Return the identifier that starts at `k`, empty when none does
"""
function wordat(v::Vector{Char}, k::Int)
    isletter(v[k]) || v[k] == '_' || return ""
    s = k
    j = k
    while j ≤ length(v) && (isletter(v[j]) || isdigit(v[j]) || v[j] == '_' || v[j] == '!')
        j += 1
    end
    return String(v[s:(j - 1)])
end


#= 这个词是不是某个宏的参数：`x = @eval f (y)` 里的 `f` 就是 =#
"""
    aftermacro(v::Vector{Char}, s::Int)

Test whether the word at `s` is an argument of a macro whose name sits just to its left
"""
function aftermacro(v::Vector{Char}, s::Int)
    k = s - 1
    while k ≥ 1 && v[k] == ' '
        k -= 1
    end
    stop = k
    while k ≥ 1 && (isletter(v[k]) || isdigit(v[k]) || v[k] ∈ ('_', '!'))
        k -= 1
    end
    return k ≥ 1 && v[k] == '@' && k < stop
end


#= 宏调用那一行里，`f (x)` 是宏的两个参数，不是调用 =#
"""
    macrouseline(v::Vector{Char})

Test whether the line carries a macro call, so `f (x)` there may mean two macro arguments
"""
function macrouseline(v::Vector{Char})
    for k ∈ 1:(length(v) - 1)
        v[k] == '@' || continue
        (isletter(v[k + 1]) || v[k + 1] == '_') && return true
    end
    return false
end


#= 调用与索引：f (x) → f(x)，E [q] → E[q] =#
"""
    rnspacecall(src::Src)

Report a space between a function name and its call or index bracket, `f (x)` becoming `f(x)`

`@recipe IntervalPlot (interval,) begin` 这类宏调用整行不碰：那里的空格分的是宏参数。
"""
function rnspacecall(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        v = mvec(src, i)
        macrouseline(v) && continue
        k = 1
        while k ≤ length(v)
            w = wordat(v, k)
            if isempty(w)
                k += 1
                continue
            end
            s = k
            k += length(w)
            j = k
            while j ≤ length(v) && v[j] == ' '
                j += 1
            end
            (j > k && j ≤ length(v) && v[j] ∈ ('(', '[')) || continue
            #= 间隔里只要有一个字符不属于代码（`MIME"text/plain"()`、`r"…"(x)` 那种
               前缀字符串），删掉空格就把字面量一起删了 =#
            all(p -> src.code[src.lines[i].start + p - 1], k:(j - 1)) || continue
            prev = s > 1 ? v[s - 1] : ' '
            #= `$dimension (1.0, 1)` 是插值后面接元组，不是调用 =#
            prev ∈ ('@', '.', ':', '\'', '$') && continue
            #= 宏名后面的词是宏参数，并成调用就改了宏收到的参数 =#
            aftermacro(v, s) && continue
            w ∈ KEYWORDS && continue
            #= `x isa (Tuple{…} where …)` 是中缀用法：删掉空格意思就变了 =#
            w ∈ INFIXWORDS && continue
            ci = src.lines[i].start + k - 1
            push!(out, viol(src, SPCALL, ci, "函数调用与索引不加空格：$w" * string(v[j]),
                            fix = "", span = ci:(ci + (j - k) - 1)))
        end
    end
    return out
end


#= 关键字后留空格：if(a) → if (a) =#
"""
    rnspacekeyword(src::Src)

Report a keyword glued to its bracket, `if(a)` becoming `if (a)`
"""
function rnspacekeyword(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        v = mvec(src, i)
        k = 1
        while k ≤ length(v)
            w = wordat(v, k)
            if isempty(w)
                k += 1
                continue
            end
            s = k
            k += length(w)
            j = k
            while j ≤ length(v) && v[j] == ' '
                j += 1
            end
            (j == k && j ≤ length(v) && v[j] == '(' && w ∈ KWPREFIX) || continue
            prev = s > 1 ? v[s - 1] : ' '
            prev ∈ ('@', '.') && continue
            ci = src.lines[i].start + j - 1
            push!(out, viol(src, SPKEYW, ci, "关键字 $w 与括号之间留一个空格",
                            fix = " (", span = ci:ci))
        end
    end
    return out
end


#= 类型注解贴紧：x :: T → x::T（结构体字段除外） =#
"""
    rntypeannospace(src::Src)

Report padded type annotations outside structs, `x :: T` becoming `x::T`

结构体字段的 `::` 反过来要留空格并对齐成列，那一段归 `struct-align` 管，这里跳过。
"""
function rntypeannospace(src::Src)
    out   = Violation[]
    spans = structspans(src)
    for i ∈ 1:length(src.lines)
        instruct(spans, i) && continue
        v = mvec(src, i)
        for (a, b, m) ∈ charmatches(r"([\p{L}\p{N}_\!\]])\s*::\s*", String(v))
            got  = String(v[a:b])
            want = string(v[a]) * "::"
            got == want && continue
            ci = src.lines[i].start + a - 1
            #= 掩码把字符串换成了空格：`var"##Ctag#232"::UInt32` 看着就像 `var    ::`，
            #  间隔里有非代码字符就不是「多打的空格」，跳过 =#
            all(j -> src.code[ci + (j - a)], (a + 1):(b - 2)) || continue
            push!(out, viol(src, SPANN, ci, "类型注解 :: 两侧不加空格",
                            fix = want, span = ci:(ci + length(got) - 1)))
        end
    end
    return out
end


register!(Rule(SPCALL, "调用不加空格", "docs/code-style.md § 空格", :error, true, rnspacecall))
register!(Rule(SPKEYW, "关键字后空格", "docs/code-style.md § 空格", :error, true, rnspacekeyword))
register!(Rule(SPANN, "类型注解空格", "docs/code-style.md § 对齐", :error, true, rntypeannospace))
