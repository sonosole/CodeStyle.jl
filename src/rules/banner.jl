# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   横幅与文件头：边框等宽、宽度不超 82、内容不出框、框后空两行
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  「制表符」在这里指的是 ┍ ┝ ┕ 这圈框线，不是 tab 字符；
#  框里的说明文字是作者写的，改它等于替作者改话，
#  所以三条横幅规则都只报不改，让人自己删字、自己补框
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const BANNER   = Symbol("banner-format")
const FILEHEAD = Symbol("fileheader-gap")
const BANWIDE  = Symbol("banner-width")

const BANTOP = r"^# ┍━+┑$"
const BANMID = r"^# ┝━+┥$"
const BANBOT = r"^# ┕━+┙$"
"""
    BANLIM

Hold the widest banner in columns
"""
const BANLIM = 82


"""
    isborder(t::AbstractString)

Test whether the line is one of the three banner borders
"""
function isborder(t::AbstractString)
    return occursin(BANTOP, t) || occursin(BANMID, t) || occursin(BANBOT, t)
end


#= 从顶行往下找横幅：到 ┕ 行为止，中途出现不像注释的行就不算横幅 =#
"""
    boxspan(src::Src, i::Int)

Return the lines of the banner that opens on line `i`, `nothing` when it never closes
"""
function boxspan(src::Src, i::Int)
    n = length(src.lines)
    j = i + 1
    while j ≤ n && j ≤ i + 40
        t = rline(src, j)
        occursin(BANBOT, t) && return i:j
        startswith(t, "#") || return nothing
        j += 1
    end
    return nothing
end


#= 所有文件头横幅的位置 =#
"""
    boxspans(src::Src)

Return the lines of every banner in the file
"""
function boxspans(src::Src)
    spans = UnitRange{Int}[]
    n     = length(src.lines)
    i     = 1
    while i ≤ n
        if occursin(BANTOP, rline(src, i))
            sp = boxspan(src, i)
            if isnothing(sp)
                i += 1
            else
                push!(spans, sp)
                i = last(sp) + 1
            end
            continue
        end
        i += 1
    end
    return spans
end


#= 横幅里三行边框要一样宽 =#
"""
    rnbanner(src::Src)

Report a banner whose three borders differ in width, without redrawing it
"""
function rnbanner(src::Src)
    out = Violation[]
    for sp ∈ boxspans(src)
        ws = [textwidth(rline(src, j)) for j ∈ sp if isborder(rline(src, j))]
        length(unique(ws)) ≤ 1 && continue
        push!(out, viol(src, BANNER, src.lines[first(sp)].start,
                        "横幅边框不等宽：$(join(ws, " / ")) 列"))
    end
    return out
end


#= 横幅不超过 82 列，框里每行也不许超出框宽 =#
"""
    rnbannerwidth(src::Src)

Report a banner wider than `BANLIM` or a line sticking out of its frame
"""
function rnbannerwidth(src::Src)
    out = Violation[]
    for sp ∈ boxspans(src)
        w = textwidth(rline(src, first(sp)))
        if w > BANLIM
            push!(out, viol(src, BANWIDE, src.lines[first(sp)].start,
                            "横幅宽 $w 列，不宜超过 $BANLIM 列"))
        end
        for j ∈ sp
            t = rline(src, j)
            isborder(t) && continue
            tw = textwidth(t)
            tw ≤ w && continue
            push!(out, viol(src, BANWIDE, src.lines[j].start,
                            "这一行 $tw 列，超出边框 $w 列"))
        end
    end
    return out
end


"""
    rnfileheader(src::Src)

Report a file header that is not followed by exactly two blank lines
"""
function rnfileheader(src::Src)
    out = Violation[]
    n   = length(src.lines)
    n ≥ 2 || return out
    startswith(rline(src, 1), "# ┍") || return out
    j = 0
    for i ∈ 2:min(n, 40)
        startswith(rline(src, i), "# ┕") && (j = i; break)
    end
    j == 0 && return out
    k = j
    while k < n && isblank(src, k + 1)
        k += 1
    end
    k - j == 2 && return out
    from = src.lines[j].stop + 1
    to   = k < n ? src.lines[k + 1].start - 1 : length(src.chars)
    push!(out, viol(src, FILEHEAD, from, "文件头框线与代码之间空两行",
                    fix = nl(src)^3, span = from:to))
    return out
end


register!(Rule(BANNER, "横幅等宽", "docs/code-style.md § 文件开头释义", :error, false, rnbanner))
register!(Rule(BANWIDE,
               "横幅不超宽",
               "docs/code-style.md § 文件开头释义",
               :error,
               false,
               rnbannerwidth))
register!(Rule(FILEHEAD,
               "文件头留白",
               "docs/code-style.md § 文件开头释义",
               :error,
               true,
               rnfileheader))
