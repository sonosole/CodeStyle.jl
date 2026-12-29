# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   成列对齐：结构体字段的 :: 与 #、连续赋值的 =、行尾注释的 #
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  重建时左半边从掩码视图取结构，右半边从原文取内容，
#  否则字符串和注释会被掩码吃掉；注释列一律留两格，
#  显示宽度用 textwidth 算，中文注释不会把列带歪
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const STRUCTALIGN = Symbol("struct-align")
const ASSIGNALIGN = Symbol("assign-align")
const CMTALIGN    = Symbol("comment-align")

"""
    FIELDPAT

Match a struct field line as `name :: type`, the leading indentation captured too
"""
const FIELDPAT = r"^(\s*)([\p{L}_][\p{L}\p{N}_!]*)\s*::\s*(.+?)\s*$"

"""
    ASSIGNPAT

Match an assignment line as `name = value`, the trailing comment excluded
"""
const ASSIGNPAT = r"^(\s*)([\p{L}_][\p{L}\p{N}_!\.]*)\s*=(?![=>])\s*(.+?)\s*$"

const EQFORBID = Set{Char}(collect("<>=!+-*/\\^&|~?"))


"""
    rstrstrip(src::Src, i::Int)

Return the code part of line `i` without its trailing spaces
"""
function rstrstrip(src::Src, i::Int)
    return rstrip(lcode(src, i))
end


#= 结构体字段的 :: 与行尾注释对齐 =#
"""
    fieldcols(src::Src, i::Int)

Return the columns where line `i`'s `::` and its trailing `#` start, the latter `0` when there is none
"""
function fieldcols(src::Src, i::Int)
    ml = mvec(src, i)
    k  = findfirst(==(':'), ml)
    isnothing(k) && return (0, 0)
    r    = src.lines[i]
    ccol = textwidth(String(src.chars[r.start:(r.start + k - 2)])) + 1
    lc   = src.lcmt[i]
    hcol = lc == 0 ? 0 : textwidth(String(src.chars[r.start:(lc - 1)])) + 1
    return (ccol, hcol)
end


"""
    rnstructalign(src::Src)

Report struct fields whose `::` or trailing `#` do not line up in one column

只看「成不成列」，不看留了几格：`::` 那一列一致、`#` 那一列一致就算合规，
`#` 前面多留几格也是合规的——把整块往右推、但每行推得一样多，照样是成列的。
"""
function rnstructalign(src::Src)
    out = Violation[]
    for (a, b) ∈ structspans(src)
        rows = Tuple{Int, String, String, String}[]
        for i ∈ (a + 1):(b - 1)
            isblank(src, i) && continue
            m = match(FIELDPAT, String(mvec(src, i)))
            m === nothing && continue
            push!(rows, (i, String(m.captures[1]), String(m.captures[2]), String(m.captures[3])))
        end
        length(rows) < 2 && continue
        cols = [fieldcols(src, r[1]) for r ∈ rows]
        cs   = [c[1] for c ∈ cols]
        hs   = [c[2] for c ∈ cols if c[2] > 0]
        (all(==(first(cs)), cs) && (isempty(hs) || all(==(first(hs)), hs))) && continue
        nw = maximum(length(r[3]) for r ∈ rows)
        tw = maximum(length(r[4]) for r ∈ rows)
        for (i, lead, name, typ) ∈ rows
            cmt  = strip(lcomment(src, i))
            body = lead * rpad(name, nw) * " :: " * rpad(typ, tw)
            want = String(isempty(cmt) ? rstrip(body) : body * "  " * cmt)
            want == rline(src, i) && continue
            r = src.lines[i]
            push!(out, viol(src, STRUCTALIGN, r.start, "结构体字段的 :: 与 # 对齐成列",
                            fix = want, span = r.start:r.stop))
        end
    end
    return out
end


#= 一行是否形如 `name = 右式`，返回名字与等号下标 =#
"""
    assignline(src::Src, i::Int)

Describe line `i` when it reads `name = value`, `nothing` otherwise
"""
function assignline(src::Src, i::Int)
    mv = mvec(src, i)
    m  = match(ASSIGNPAT, String(mv))
    m === nothing && return nothing
    la = length(m.captures[1])
    eq = la + length(m.captures[2]) + 1
    while eq ≤ length(mv) && mv[eq] == ' '
        eq += 1
    end
    eq ≤ length(mv) && mv[eq] == '=' || return nothing
    eq > 1 && mv[eq - 1] ∈ EQFORBID && return nothing
    return (lead = String(m.captures[1]), name = String(m.captures[2]), eq = eq)
end


#= 连续赋值的 = 对齐成列 =#
"""
    rnassignalign(src::Src)

Report a run of consecutive assignments whose `=` do not line up in one column
"""
function rnassignalign(src::Src)
    out  = Violation[]
    cont = contmarks(src)
    n    = length(src.lines)
    i    = 1
    while i ≤ n
        run = Int[]
        while i ≤ n && !cont[i] && !isblank(src, i) && !isnothing(assignline(src, i))
            push!(run, i)
            i += 1
        end
        if length(run) ≥ 2
            info = [assignline(src, k) for k ∈ run]
            w    = maximum(length(x.name) for x ∈ info)
            for (k, x) ∈ zip(run, info)
                ov   = ovec(src, k)
                fin  = src.lcmt[k] == 0 ? length(ov) : src.lcmt[k] - src.lines[k].start
                rhs  = strip(String(ov[(x.eq + 1):fin]))
                body = String(x.lead) * rpad(String(x.name), w) * " = " * rhs
                want = rebuildline(src, k, body; gap = cmtgap(src, k))
                want == rline(src, k) && continue
                r = src.lines[k]
                push!(out, viol(src, ASSIGNALIGN, r.start, "连续赋值的 = 对齐成列",
                                fix = want, span = r.start:r.stop))
            end
        end
        isempty(run) && (i += 1)
    end
    return out
end


#= 行尾注释的 # 对齐到同一列 =#
"""
    rncmtalign(src::Src)

Report a run of trailing comments whose `#` do not line up in one column
"""
function rncmtalign(src::Src)
    out  = Violation[]
    cont = contmarks(src)
    str  = structspans(src)
    n    = length(src.lines)
    i    = 1
    while i ≤ n
        run = Int[]
        while i ≤ n && src.lcmt[i] ≠ 0 && !cont[i] && !isblank(src, i) &&
                  !isempty(strip(rstrstrip(src, i))) && !instruct(str, i)
            push!(run, i)
            i += 1
        end
        if length(run) ≥ 2
            codes = [rstrstrip(src, k) for k ∈ run]
            w     = maximum(textwidth(c) for c ∈ codes)
            for (k, c) ∈ zip(run, codes)
                cmt  = strip(lcomment(src, k))
                body = c * " "^(w - textwidth(c) + 2) * cmt
                body == rline(src, k) && continue
                r = src.lines[k]
                push!(out, viol(src, CMTALIGN, r.start, "行尾注释的 # 对齐到同一列",
                                fix = body, span = r.start:r.stop))
            end
        end
        isempty(run) && (i += 1)
    end
    return out
end


register!(Rule(STRUCTALIGN,
               "结构体字段对齐",
               "docs/code-style.md § 对齐",
               :error,
               true,
               rnstructalign))
register!(Rule(ASSIGNALIGN, "赋值对齐", "docs/code-style.md § 对齐", :warn, true, rnassignalign))
register!(Rule(CMTALIGN, "行尾注释对齐", "docs/code-style.md § 对齐", :warn, true, rncmtalign))
