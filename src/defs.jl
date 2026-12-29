# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   顶层结构与定义：块边界、函数签名、参数拆分
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  只做「按行 + 括号深度」的轻量解析，不建 AST：
#  `end` 只在行首（或 `; end`）算闭合，`A[end]` 这类下标不算，
#  这样留得下原字符下标，改完能把文本精确拼回去
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const BLOCKKEY  = "function|macro|for|while|if|let|begin|try|quote|struct|module"
const BLOCKOPEN = Regex("^(?:" * BLOCKKEY * "|baremodule|primitive\\s+type|abstract\\s+type)\\b")
const TYPEFORM  = "^function\\s+[\\p{L}_][\\p{L}\\p{N}_!]*\\s*\\(.*\\)"
const SHORTFORM = Regex("^(?:[\\p{L}_][\\p{L}\\p{N}_!]*\\s*\\(.*\\)|" * TYPEFORM * ")\\s*" *
                        "(?:where\\b[^=]*)?\\s*(?:::[^=]*)?=(?!=)")


function shortdecl(ml::AbstractString)
    return occursin(SHORTFORM, lstrip(ml))
end


function blockdelta(ml::AbstractString)
    d     = 0
    front = lstrip(ml)
    #= begin 只会开块，写在 `cond && begin` 里也一样要算，开头那个不重复算 =#
    nbegin = length(collect(eachmatch(r"\bbegin\b", front)))
    if occursin(BLOCKOPEN, front) && !startswith(front, "begin")
        d += nbegin + 1
    elseif occursin(r"^(?:mutable\s+)?struct\b", front)
        d += nbegin + 1
    else
        d += nbegin
    end
    for _ ∈ eachmatch(r"\bdo\b", ml)
        d += 1
    end
    #= 只有「整行结尾的 end」才收块；`A[end]`、`1:(end - 3)` 里的 end 是下标 =#
    for m ∈ eachmatch(r"\bend\b", ml)
        tail = String(ml[m.offset:end])
        isempty(strip(tail[4:end])) && (d -= 1)
    end
    return d
end


function blockend(src::Src, i::Int)
    ml  = mline(src, i)
    det = blockdelta(ml)
    if occursin(BLOCKOPEN, lstrip(ml)) && shortdecl(ml)
        det -= 1
    end
    j = i
    while det > 0 && j < length(src.lines)
        j   += 1
        det += blockdelta(mline(src, j))
    end
    return j
end


function docclose(src::Src, i::Int)
    count('"', rline(src, i)) ≥ 6 && return i
    j = i
    while j < length(src.lines)
        j += 1
        occursin("\"\"\"", rline(src, j)) && return j
    end
    return j
end


function nextcontent(src::Src, i::Int)
    j = i
    while j < length(src.lines) && isblank(src, j + 1)
        j += 1
    end
    return min(j + 1, length(src.lines))
end


#= 顶层条目：kind 取 :function / :macro / :struct / :type / :module / :stmt =#
function topitems(src::Src)
    return itemsfrom(src, 1, length(src.lines))
end


#= 模块体内的定义也是顶层条目，否则模块一包，函数类规则就全瞎了 =#
function pushitem!(items::Vector{NamedTuple}, src::Src, it::NamedTuple)
    (it.kind === :module && it.stop > it.anchor) || return push!(items, it)
    push!(items, merge(it, (stop = it.anchor,)))
    return append!(items, itemsfrom(src, it.anchor + 1, it.stop - 1))
end


function itemsfrom(src::Src, from::Int, to::Int)
    items = NamedTuple[]
    i     = from
    while i ≤ to
        isblank(src, i) && (i += 1; continue)
        raw = lstrip(rline(src, i))
        startswith(raw, "\"\"\"") && begin
            stop = docclose(src, i)
            j    = nextcontent(src, stop)
            j > to && break
            it   = topitem(src, j, i)
            pushitem!(items, src, it)
            i = it.stop + 1
            continue
        end
        startswith(raw, "#") && (i += 1; continue)
        it = topitem(src, i, i)
        pushitem!(items, src, it)
        i = it.stop + 1
    end
    return items
end


function topitem(src::Src, i::Int, from::Int)
    ml   = mline(src, i)
    f    = lstrip(ml)
    name = ""
    kind = :stmt
    stop = i
    if occursin(r"^(?:export|using|import|include|const)\b", f)
        nm   = match(r"^(?:export|using|import|include|const)\s+([\p{L}_][\p{L}\p{N}_!]*)", f)
        name = isnothing(nm) ? "" : String(nm.captures[1])
    elseif shortdecl(f)
        kind = :function
    else
        nm   = match(r"^(?:function|macro)\s+([\p{L}_][\p{L}\p{N}_!]*)", f)
        name = isnothing(nm) ? "" : String(nm.captures[1])
        if occursin(r"^(?:function|macro)\b", f)
            kind = occursin(r"^macro\b", f) ? :macro : :function
            stop = blockend(src, i)
        elseif occursin(r"^(?:mutable\s+)?struct\b", f)
            kind = :struct
            nm   = match(r"struct\s+([\p{L}_][\p{L}\p{N}_!]*)", f)
            !isnothing(nm) && (name = String(nm.captures[1]))
            stop = blockend(src, i)
        elseif occursin(r"^(?:abstract|primitive)\s+type\b", f)
            kind = :type
            nm   = match(r"type\s+([\p{L}_][\p{L}\p{N}_!]*)", f)
            !isnothing(nm) && (name = String(nm.captures[1]))
            stop = blockend(src, i)
        elseif occursin(r"^module\b", f)
            kind = :module
            nm   = match(r"^module\s+([\p{L}_][\p{L}\p{N}_!]*)", f)
            !isnothing(nm) && (name = String(nm.captures[1]))
            stop = blockend(src, i)
        end
    end
    return (kind = kind, name = name, start = from, anchor = i, stop = stop)
end


function finddefs(src::Src)
    return filter(it -> it.kind ∈ (:function, :macro), topitems(src))
end


#= 定义行上参数区的括号配对，返回 (左括号, 右括号) =#
function parenspan(src::Src, i::Int)
    r    = src.lines[i]
    open = 0
    for j ∈ r
        if src.code[j] && src.chars[j] == '('
            open = j
            break
        end
    end
    open == 0 && return nothing
    d = 0
    j = open
    n = length(src.chars)
    while j ≤ n
        if src.code[j]
            c = src.chars[j]
            c == '(' && (d += 1)
            if c == ')'
                d -= 1
                d == 0 && return (open, j)
            end
        end
        j += 1
    end
    return nothing
end


function argtext(src::Src, open::Int, close::Int)
    raw = String(src.chars[(open + 1):(close - 1)])
    return strip(replace(raw, r"\s+" => " "))
end


#= 按顶层逗号 / 分号切参数：返回 (位置参数, 关键字参数) =#
function splitargs(src::Src, open::Int, close::Int)
    pos  = String[]
    kw   = String[]
    buf  = IOBuffer()
    d    = 0
    inkw = false
    for j ∈ (open + 1):(close - 1)
        c = src.chars[j]
        if src.code[j]
            c ∈ ('(', '[', '{') && (d += 1)
            c ∈ (')', ']', '}') && (d -= 1)
            if d == 0 && c == ';'
                s = strip(replace(String(take!(buf)), r"\s+" => " "))
                isempty(s) || push!(pos, s)
                inkw = true
                continue
            elseif d == 0 && c == ','
                s = strip(replace(String(take!(buf)), r"\s+" => " "))
                isempty(s) || push!(inkw ? kw : pos, s)
                continue
            end
        end
        c == '\n' ? print(buf, ' ') : print(buf, c)
    end
    s = strip(replace(String(take!(buf)), r"\s+" => " "))
    isempty(s) || push!(inkw ? kw : pos, s)
    return pos, kw
end


function indentof(src::Src, i::Int)
    ml = mline(src, i)
    return length(ml) - length(lstrip(ml))
end


#= 定义名 =#
function defname(src::Src, i::Int)
    f = lstrip(mline(src, i))
    m = match(r"^(?:function\s+|macro\s+|struct\s+)?([\p{L}_][\p{L}\p{N}_!]*)", f)
    return m === nothing ? "" : String(m.captures[1])
end
