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

const KWPREFIX = Set{String}(["if", "elseif", "while", "for", "return", "let", "do", "catch",
                              "where", "in", "and", "or", "not"])


#= 词法上的标识符：字母/数字/_/!，允许 Unicode =#
function wordat(v::Vector{Char}, k::Int)
    isletter(v[k]) || v[k] == '_' || return ""
    s = k
    j = k
    while j ≤ length(v) && (isletter(v[j]) || isdigit(v[j]) || v[j] == '_' || v[j] == '!')
        j += 1
    end
    return String(v[s:(j - 1)])
end


#= 调用与索引：f (x) → f(x)，E [q] → E[q] =#
function rnspacecall(src::Src)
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
            (j > k && j ≤ length(v) && v[j] ∈ ('(', '[')) || continue
            prev = s > 1 ? v[s - 1] : ' '
            prev ∈ ('@', '.', ':', '\'') && continue
            w ∈ KEYWORDS && continue
            ci = src.lines[i].start + k - 1
            push!(out, viol(src, SPCALL, ci, "函数调用与索引不加空格：$w" * string(v[j]),
                            fix = "", span = ci:(ci + (j - k) - 1)))
        end
    end
    return out
end


#= 关键字后留空格：if(a) → if (a) =#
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
            push!(out, viol(src, SPANN, ci, "类型注解 :: 两侧不加空格",
                            fix = want, span = ci:(ci + length(got) - 1)))
        end
    end
    return out
end


register!(Rule(SPCALL, "调用不加空格", "docs/code-style.md § 空格", :error, true, rnspacecall))
register!(Rule(SPKEYW, "关键字后空格", "docs/code-style.md § 空格", :error, true, rnspacekeyword))
register!(Rule(SPANN, "类型注解空格", "docs/code-style.md § 对齐", :error, true, rntypeannospace))
