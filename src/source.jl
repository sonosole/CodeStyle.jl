# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   源码视图：字符下标、行区间、「代码 / 非代码」掩码
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  所有规则只读本文件给出的视图，不自己再扫一遍字符串
#  掩码把注释、字符串、字符字面量、命令字面量换成空格，
#  于是按行做正则既不会误伤字符串内容，字符列号也保持不变
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    Src(path, text, chars, lines, lcmt, code, eol)

Return the per-file view every rule reads from

`lines` holds the character range of each line without its line ending, `lcmt` gives the
start of the trailing `#` comment on each line (0 when there is none), `code` marks which
characters belong to code, and `eol` records the line ending the file itself uses, so
inserted lines match it.

!!! note
    规则一律读 `mline` / `mvec`（掩过码的视图），别去读 `rline` 判代码，
    否则字符串里的 `#`、`"="` 都会被当成语法
"""
struct Src
    path  :: String
    text  :: String
    chars :: Vector{Char}
    lines :: Vector{UnitRange{Int}}  # 每行字符区间，不含行尾换行（CRLF 的 \r 也不含）
    lcmt  :: Vector{Int}             # 行注释起点，0 表示无
    code  :: BitVector               # 每字符是否属于代码
    eol   :: String                  # 这个文件用的换行符，插行时照它写
end


#= 往文件里插入换行时用文件自己的换行符，别把 CRLF 文件改成混合行尾 =#
"""
    nl(src::Src)

Return the line ending this file uses
"""
nl(src::Src) = src.eol


#= 行尾的 \r 属于换行符，不属于行内容 =#
"""
    stripcr(chars::Vector{Char}, a::Int, b::Int)

Strip the trailing carriage return of one line so a CRLF file aligns like an LF one
"""
function stripcr(chars::Vector{Char}, a::Int, b::Int)
    (b ≥ a && chars[b] == '\r') && return a:(b - 1)
    return a:b
end


# ── 字符扫描原语 ───────────────────────────────────────────────────────


"""
    countnl(chars::Vector{Char}, from::Int, to::Int)

Count the line breaks inside `chars[from:to]`
"""
function countnl(chars::Vector{Char}, from::Int, to::Int)
    n = 0
    for i ∈ from:to
        chars[i] == '\n' && (n += 1)
    end
    return n
end


"""
    markfalse!(code::BitVector, from::Int, to::Int)

Mark `code[from:to]` as non-code in place
"""
function markfalse!(code::BitVector, from::Int, to::Int)
    for i ∈ from:min(to, length(code))
        code[i] = false
    end
    return nothing
end


#= 块注释 #= ... =# 允许嵌套，返回结束位置之后的下标 =#
"""
    skipblock(chars::Vector{Char}, i::Int)

Return the index just past the `#= ... =#` block that opens at `i`, nesting allowed
"""
function skipblock(chars::Vector{Char}, i::Int)
    n     = length(chars)
    depth = 0
    j     = i
    while j ≤ n
        if chars[j] == '#' && j < n && chars[j + 1] == '='
            depth += 1
            j += 2
        elseif chars[j] == '=' && j < n && chars[j + 1] == '#'
            depth -= 1
            j += 2
            depth ≤ 0 && return j
        else
            j += 1
        end
    end
    return n + 1
end


"""
    skiptriple(chars::Vector{Char}, i::Int)

Return the index just past the triple-quoted string that opens at `i`
"""
function skiptriple(chars::Vector{Char}, i::Int)
    n = length(chars)
    j = i + 3
    while j ≤ n
        if chars[j] == '\\'
            j += 2
        elseif chars[j] == '"' && j + 2 ≤ n && chars[j + 1] == '"' && chars[j + 2] == '"'
            return j + 3
        else
            j += 1
        end
    end
    return n + 1
end


"""
    skipstring(chars::Vector{Char}, i::Int)

Return the index just past the `"` string that opens at `i`
"""
function skipstring(chars::Vector{Char}, i::Int)
    n = length(chars)
    j = i + 1
    while j ≤ n
        c = chars[j]
        if c == '\\'
            j += 2
        elseif c == '"'
            return j + 1
        else
            j += 1
        end
    end
    return n + 1
end


"""
    skipchar(chars::Vector{Char}, i::Int)

Return the index just past the character literal that opens at `i`
"""
function skipchar(chars::Vector{Char}, i::Int)
    n = length(chars)
    j = i + 1
    while j ≤ n
        c = chars[j]
        if c == '\\'
            j += 2
        elseif c == '\''
            return j + 1
        elseif c == '\n'
            return i + 1
        else
            j += 1
        end
    end
    return i + 1
end


"""
    skipcmd(chars::Vector{Char}, i::Int)

Return the index just past the backtick command that opens at `i`
"""
function skipcmd(chars::Vector{Char}, i::Int)
    n = length(chars)
    j = i + 1
    while j ≤ n
        c = chars[j]
        if c == '\\'
            j += 2
        elseif c == '`'
            return j + 1
        else
            j += 1
        end
    end
    return n + 1
end


#= 撇号是 adjoint 还是字符字面量：看前一个非空白字符 =#
"""
    isadjoint(chars::Vector{Char}, i::Int)

Test whether the apostrophe at `i` is an adjoint mark rather than a character literal
"""
function isadjoint(chars::Vector{Char}, i::Int)
    i == 1 && return false
    p = chars[i - 1]
    return isletter(p) || isdigit(p) || p ∈ (')', ']', '}', '!', '\'', '_')
end


"""
    skimcode(chars::Vector{Char}, nline::Int)

Return the code mask and the per-line comment starts of one file
"""
function skimcode(chars::Vector{Char}, nline::Int)
    n    = length(chars)
    code = trues(n)
    lcmt = zeros(Int, nline)
    li   = 1
    i    = 1
    while i ≤ n
        c = chars[i]
        if c == '\n'
            li += 1
            i  += 1
        elseif c == '#'
            if i < n && chars[i + 1] == '='
                j = skipblock(chars, i)
                markfalse!(code, i, j - 1)
                li += countnl(chars, i, j - 1)
                i = j
            else
                lcmt[li] = i
                while i ≤ n && chars[i] ≠ '\n'
                    code[i] = false
                    i += 1
                end
            end
        elseif c == '"'
            trip = i + 2 ≤ n && chars[i + 1] == '"' && chars[i + 2] == '"'
            j    = trip ? skiptriple(chars, i) : skipstring(chars, i)
            markfalse!(code, i, j - 1)
            li += countnl(chars, i, j - 1)
            i = j
        elseif c == '`'
            j = skipcmd(chars, i)
            markfalse!(code, i, j - 1)
            li += countnl(chars, i, j - 1)
            i = j
        elseif c == '\'' && !isadjoint(chars, i)
            j = skipchar(chars, i)
            markfalse!(code, i, j - 1)
            i = j
        else
            i += 1
        end
    end
    return code, lcmt
end


"""
    splitlines(chars::Vector{Char})

Return the character range of every line, the line ending and any carriage return excluded
"""
function splitlines(chars::Vector{Char})
    lines = UnitRange{Int}[]
    from  = 1
    n     = length(chars)
    for i ∈ 1:n
        if chars[i] == '\n'
            push!(lines, stripcr(chars, from, i - 1))
            from = i + 1
        end
    end
    from ≤ n && push!(lines, stripcr(chars, from, n))
    isempty(lines) && push!(lines, 1:0)
    return lines
end


"""
    parsesrc(path::String, text::String; mask::Bool = true)

Compose the `Src` view of `text`, masking comments and literals when `mask` is true

Markdown passes `mask = false`：那里 `#` 是标题、`\$` 是公式，掩掉就等于什么都没查。

# Example
```julia
julia> src = CodeStyle.parsesrc("a.jl", "x = 1  # one");

julia> CodeStyle.mline(src, 1)
"x = 1       "
```
"""
function parsesrc(path::String, text::String; mask::Bool = true)
    chars = collect(text)
    lines = splitlines(chars)
    code  = trues(length(chars))
    lcmt  = zeros(Int, length(lines))
    mask && ((code, lcmt) = skimcode(chars, length(lines)))
    eol   = occursin("\r\n", text) ? "\r\n" : "\n"
    return Src(path, text, chars, lines, lcmt, code, eol)
end


"""
    readsrc(path::AbstractString)

Read one Julia file into a masked `Src`
"""
function readsrc(path::AbstractString)
    return parsesrc(String(path), read(path, String))
end


"""
    readmd(path::AbstractString)

Read one markdown file into an unmasked `Src`
"""
function readmd(path::AbstractString)
    return parsesrc(String(path), read(path, String); mask = false)
end


# ── 行列换算 ───────────────────────────────────────────────────────────


"""
    locof(src::Src, ci::Int)

Return the line and column of character index `ci`
"""
function locof(src::Src, ci::Int)
    for (k, r) ∈ enumerate(src.lines)
        ci ≤ r.stop && return k, ci - r.start + 1
    end
    last = length(src.lines)
    return last, max(ci - src.lines[last].start + 1, 1)
end


#= 字符下标 → (行, 列)；落在换行符上时算作上一行的行尾 =#
"""
    at(src::Src, ci::Int)

Return the line and column of `ci`, counting a line break as the end of the line above
"""
function at(src::Src, ci::Int)
    ci = clamp(ci, 1, max(length(src.chars), 1))
    if ci > 1 && ci ≤ length(src.chars) && src.chars[ci] == '\n'
        k, c = locof(src, ci - 1)
        return k, c + 1
    end
    k, c = locof(src, ci)
    return k, max(c, 1)
end


#= 整行区间，含行尾换行（末行没有换行时就到文件末尾） =#
"""
    lspan(src::Src, i::Int)

Return the character range of line `i` including its line ending
"""
function lspan(src::Src, i::Int)
    r    = src.lines[i]
    stop = i < length(src.lines) ? r.stop + 1 : length(src.chars)
    return r.start:stop
end


#= 行首之前的位置，用来插入新行 =#
"""
    lhead(src::Src, i::Int)

Return the index just before line `i` starts, which is where a new line goes
"""
function lhead(src::Src, i::Int)
    i ≤ length(src.lines) ? src.lines[i].start : length(src.chars) + 1
end


#= 掩码后的整行文本：等长，非代码字符变成空格 =#
"""
    mline(src::Src, i::Int)

Return line `i` with everything outside code blanked out
"""
function mline(src::Src, i::Int)
    return String(mvec(src, i))
end


#= 掩码后的整行字符向量，按字符下标可以直接比较 =#
"""
    mvec(src::Src, i::Int)

Return the masked characters of line `i` as a vector
"""
function mvec(src::Src, i::Int)
    r = src.lines[i]
    return [src.code[j] ? src.chars[j] : ' ' for j ∈ r]
end


#= 原文整行文本 =#
"""
    rline(src::Src, i::Int)

Return line `i` as written
"""
function rline(src::Src, i::Int)
    r = src.lines[i]
    return String(src.chars[r])
end


#= 原文整行字符向量，按字符下标可以直接取 =#
"""
    ovec(src::Src, i::Int)

Return the characters of line `i` as written
"""
function ovec(src::Src, i::Int)
    return src.chars[src.lines[i]]
end


#= 行内注释（含 # 本身），没有则为空串 =#
"""
    lcomment(src::Src, i::Int)

Return the trailing comment of line `i`, `#` included, or an empty string
"""
function lcomment(src::Src, i::Int)
    ci = src.lcmt[i]
    ci == 0 && return ""
    r = src.lines[i]
    return String(src.chars[ci:r.stop])
end


#= 注释之前的代码部分（原文，不做掩码） =#
"""
    lcode(src::Src, i::Int)

Return the code part of line `i`, the trailing comment excluded
"""
function lcode(src::Src, i::Int)
    r    = src.lines[i]
    ci   = src.lcmt[i]
    stop = ci == 0 ? r.stop : ci - 1
    stop < r.start && return ""
    return String(src.chars[r.start:stop])
end


"""
    isblank(src::Src, i::Int)

Test whether line `i` holds nothing but whitespace
"""
function isblank(src::Src, i::Int)
    return all(j -> isspace(src.chars[j]), src.lines[i])
end


"""
    nchars(src::Src, ci::Int)

Return 1 when `ci` still addresses a character, 0 when it is past the end
"""
function nchars(src::Src, ci::Int)
    return length(src.chars) < ci ? 0 : 1
end


#= 字符串里字节下标 → 字符列号 =#
"""
    charcol(s::AbstractString, b::Int)

Convert a byte offset inside `s` into a character column
"""
function charcol(s::AbstractString, b::Int)
    b ≤ 1 && return 1
    return length(s[1:prevind(s, b)]) + 1
end


#= 正则命中折成字符区间 (起, 止, 文本)，偏移先从字节换成字符 =#
"""
    charmatches(re::Regex, s::String)

Collect the matches of `re` as character ranges plus the matched text
"""
function charmatches(re::Regex, s::String)
    out = Tuple{Int, Int, String}[]
    for m ∈ eachmatch(re, s)
        a = charcol(s, m.offset)
        push!(out, (a, a + length(m.match) - 1, String(m.match)))
    end
    return out
end


#= 按空白量算的显示宽度，供横幅与对齐用 =#
"""
    widths(s::AbstractString)

Return the display width of `s`, East Asian characters counting two columns
"""
function widths(s::AbstractString)
    return textwidth(s)
end
