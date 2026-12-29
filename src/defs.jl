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


"""
    shortdecl(ml::AbstractString)

Test whether a masked line is a definition written without `function`
"""
function shortdecl(ml::AbstractString)
    return occursin(SHORTFORM, lstrip(ml))
end


"""
    blockdelta(ml::AbstractString)

Return how many blocks one masked line opens minus how many it closes

`end` 只在行尾或 `; end` 才算收块，`A[end]`、`1:(end - 3)` 里的 `end` 是下标。
"""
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
    #= 开块关键字落在值位置（`tok = try`、`x = let`、`y = if c`）也算开块：
    #  漏了它，后面那个 `end` 就会当成收掉外面这一层，条目少一段，
    #  顶层空行、对齐这些靠条目的规则全跟着错位（`begin` 上面已经数过） =#
    for _ ∈ eachmatch(r"(?<![=!<>])=(?!=)\s*(?:try|let|if|for|while|quote)\b", ml)
        d += 1
    end
    #= 只有「整行结尾的 end」才收块；`A[end]`、`1:(end - 3)` 里的 end 是下标 =#
    for m ∈ eachmatch(r"\bend\b", ml)
        tail = String(ml[m.offset:end])
        isempty(strip(tail[4:end])) && (d -= 1)
    end
    return d
end


"""
    blockend(src::Src, i::Int)

Return the line where the block opened on line `i` ends
"""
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


"""
    docclose(src::Src, i::Int)

Return the line where the docstring opened on line `i` closes
"""
function docclose(src::Src, i::Int)
    count('"', rline(src, i)) ≥ 6 && return i
    j = i
    while j < length(src.lines)
        j += 1
        occursin("\"\"\"", rline(src, j)) && return j
    end
    return j
end


"""
    docend(src::Src, i::Int)

Return the last line of the docstring that starts on line `i`

单行 `"…"` 也是 docstring，它一行就完了；只有三引号才往后找收尾行。
把单行的也交给 `docclose` 就会一路找到文件末尾，插空行、删空行都会改错。
"""
function docend(src::Src, i::Int)
    startswith(lstrip(rline(src, i)), "\"\"\"") || return i
    return docclose(src, i)
end


"""
    nextcontent(src::Src, i::Int)

Return the first non-blank line after line `i`
"""
function nextcontent(src::Src, i::Int)
    j = i
    while j < length(src.lines) && isblank(src, j + 1)
        j += 1
    end
    return min(j + 1, length(src.lines))
end


#= 顶层条目：kind 取 :function / :macro / :struct / :type / :module / :stmt =#
"""
    topitems(src::Src)

Return every top-level item of the file, module bodies included
"""
function topitems(src::Src)
    return itemsfrom(src, 1, length(src.lines))
end


#= 模块体内的定义也是顶层条目，否则模块一包，函数类规则就全瞎了 =#
"""
    pushitem!(items::Vector{NamedTuple}, src::Src, it::NamedTuple)

Append one item, unrolling a `module` body so its definitions also count as top level
"""
function pushitem!(items::Vector{NamedTuple}, src::Src, it::NamedTuple)
    (it.kind === :module && it.stop > it.anchor) || return push!(items, it)
    push!(items, merge(it, (stop = it.anchor,)))
    return append!(items, itemsfrom(src, it.anchor + 1, it.stop - 1))
end


"""
    closetriple(src::Src, i::Int)

Test whether the triple quote on line `i` closes a block string instead of opening a docstring

块串（`raw` 加三引号那种）的收尾三引号也长在行首，光看「行首是三引号、后面没代码」
会把它当成新 docstring 的起点：接下来那个定义就被判成「文档脱挂」，
`correct = true` 时还会去动它跟前的空行。数前面出现过多少组三引号，
奇数说明这一行是在收尾。
"""
function closetriple(src::Src, i::Int)
    k = first(src.lines[i]) - 1
    n = 0
    for j ∈ 1:(k - 2)
        if src.chars[j] == '"' && src.chars[j + 1] == '"' && src.chars[j + 2] == '"'
            n += 1
        end
    end
    return isodd(n)
end


"""
    isdocline(src::Src, i::Int)

Test whether line `i` is the opening line of a docstring candidate

只认「整行除了字符串什么都没有」：多行表达式续行以 `"` 开头时掩码后还留着代码，
不能当 docstring，否则整个顶层条目会从那里错位。块串的收尾三引号也长这样，
先用 `closetriple` 排掉。
"""
function isdocline(src::Src, i::Int)
    raw = lstrip(rline(src, i))
    return startswith(raw, "\"") &&
           count('"', raw) ≥ 2 &&
           isempty(strip(mline(src, i))) &&
           !closetriple(src, i)
end


"""
    itemsfrom(src::Src, from::Int, to::Int)

Collect the top-level items between two lines, each docstring attached to its definition

带三引号的语句（比如赋值给一个块串）整段跳过它自己的正文：
否则块串里那些行会被当成一条条顶层语句，后面的空行检查就全乱了。
"""
function itemsfrom(src::Src, from::Int, to::Int)
    items = NamedTuple[]
    i     = from
    while i ≤ to
        isblank(src, i) && (i += 1; continue)
        raw = lstrip(rline(src, i))
        #= 三引号块串与单行 `"…"` 都可能是 docstring：都要和下面那个定义并成一条，
        #  否则顶层空行规则会往它与定义之间插空行，文档就脱挂了。
        #  连着两个 docstring（前一个是没挂到定义上的孤立字符串）也要一起并进来：
        #  只并最近那个的话，前一个会变成「自有一条」，空行规则就插到它俩中间，
        #  等于把后一个文档从定义上摘下来，语法树会变。 =#
        if isdocline(src, i)
            stop = docend(src, i)
            j    = nextcontent(src, stop)
            while j ≤ to && isdocline(src, j)
                stop = docend(src, j)
                j    = nextcontent(src, stop)
            end
            j > to && break
            it   = topitem(src, j, i)
            pushitem!(items, src, it)
            i = it.stop + 1
            continue
        end
        startswith(raw, "#") && (i += 1; continue)
        it = topitem(src, i, i)
        pushitem!(items, src, it)
        #= 语句自己带了块串就跳到串尾，串里的行不算顶层语句 =#
        tail = fenceat(rline(src, i)) ? docclose(src, i) : it.stop
        i    = max(it.stop, tail) + 1
    end
    return items
end


"""
    topitem(src::Src, i::Int, from::Int)

Describe one item: its kind, its name, where it starts, where its header is, where it ends

`from` 是条目的起始行（有 docstring 时就是三引号那行），`anchor` 是真正的定义行。
"""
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


"""
    finddefs(src::Src)

Return the function and macro items of the file
"""
function finddefs(src::Src)
    return filter(it -> it.kind ∈ (:function, :macro), topitems(src))
end


#= 定义行上参数区的括号配对，返回 (左括号, 右括号) =#
"""
    parenspan(src::Src, i::Int)

Return the `(` and `)` of the argument list on line `i`, `nothing` when there is none
"""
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


"""
    argtext(src::Src, open::Int, close::Int)

Return the argument text between two brackets, inner whitespace squeezed to one space
"""
function argtext(src::Src, open::Int, close::Int)
    raw = String(src.chars[(open + 1):(close - 1)])
    return strip(replace(raw, r"\s+" => " "))
end


#= 按顶层逗号 / 分号切参数：返回 (位置参数, 关键字参数) =#
"""
    splitargs(src::Src, open::Int, close::Int)

Split an argument list into positional arguments and keyword arguments
"""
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


"""
    indentof(src::Src, i::Int)

Return the indentation width of line `i`
"""
function indentof(src::Src, i::Int)
    ml = mline(src, i)
    return length(ml) - length(lstrip(ml))
end


#= 定义名 =#
"""
    defname(src::Src, i::Int)

Return the name a definition line introduces
"""
function defname(src::Src, i::Int)
    f = lstrip(mline(src, i))
    m = match(r"^(?:function\s+|macro\s+|struct\s+)?([\p{L}_][\p{L}\p{N}_!]*)", f)
    return m === nothing ? "" : String(m.captures[1])
end
