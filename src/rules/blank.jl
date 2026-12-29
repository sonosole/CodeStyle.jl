# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   空行与空白：制表符、行尾空格、连续空行、文件末尾、顶层间距
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  规范给的表格是「顶层之间写 3 行空行，机检只要求 ≥ 2」，
#  所以只写 2 行的按 info 提示补齐，少于 2 行的才按 error 处理
#  连续空行上限 3，正好和顶层间距同值，两条规则不会互相拆台
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const INDENTTAB  = Symbol("indent-tab")
const TAILSPACE  = Symbol("trailing-space")
const BLANKMAX   = Symbol("blank-max")
const EOFLINE    = Symbol("eof-newline")
const DOCATTACH  = Symbol("docstring-attach")
const BLANKTOP   = Symbol("blank-toplevel")


#= 行首制表符换成 4 个空格；字符串里面的行首空白是数据，不碰 =#
"""
    rnindenttab(src::Src)

Report indentation written with tabs and rewrite each tab as four spaces

行首落在字符串或块注释里的不算缩进：那里的 tab 是字面量内容，换掉就改了数据。
"""
function rnindenttab(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        r = src.lines[i]
        k = r.start
        while k ≤ r.stop && (src.chars[k] == '\t' || src.chars[k] == ' ')
            k += 1
        end
        k == r.start && continue
        lead = String(src.chars[r.start:(k - 1)])
        occursin('\t', lead) || continue
        #= 文字面量里的 tab 属于内容，不当缩进 =#
        src.code[r.start] || continue
        push!(out, viol(src, INDENTTAB, r.start, "缩进用 4 个空格，不用制表符",
                        fix = replace(lead, '\t' => "    "), span = r.start:(k - 1)))
    end
    return out
end


#= 行尾不留空格；落在字符串里的行尾空格是数据，不碰 =#
"""
    rntrailspace(src::Src)

Report spaces left at the end of a line

删空格前先看一眼那串空格在不在字符串里：多行字符串的行尾空格是字面量的一部分，
删了就改了取值；落在注释里的照删，注释的行尾空格反正没人读。
"""
function rntrailspace(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        r = src.lines[i]
        k = r.stop
        while k ≥ r.start && src.chars[k] == ' '
            k -= 1
        end
        k == r.stop && continue
        j = max(k, r.start)
        src.code[j] || (src.lcmt[i] ≠ 0 && j ≥ src.lcmt[i]) || continue
        from = max(k + 1, r.start)
        push!(out, viol(src, TAILSPACE, from, "行尾不留空格", fix = "", span = from:r.stop))
    end
    return out
end


"""
    blankruns(src::Src)

Return the ranges of consecutive blank lines
"""
function blankruns(src::Src)
    runs = UnitRange{Int}[]
    i    = 1
    n    = length(src.lines)
    while i ≤ n
        if isblank(src, i)
            j = i
            while j < n && isblank(src, j + 1)
                j += 1
            end
            push!(runs, i:j)
            i = j + 1
        else
            i += 1
        end
    end
    return runs
end


#= 连续空行上限 3 =#
"""
    rnblankmax(src::Src)

Report more than three blank lines in a row
"""
function rnblankmax(src::Src)
    out = Violation[]
    for run ∈ blankruns(src)
        length(run) ≤ 3 && continue
        from = src.lines[first(run)].start
        fin  = last(run)
        stop = fin < length(src.lines) ? src.lines[fin + 1].start - 1 : length(src.chars)
        push!(out, viol(src, BLANKMAX, from, "连续空行不超过 3 行",
                        fix = nl(src)^3, span = from:stop))
    end
    return out
end


#= 文件以单个换行结尾（CRLF 文件就是单个 \r\n） =#
"""
    rneofline(src::Src)

Report a file that does not end with exactly one line ending of its own kind
"""
function rneofline(src::Src)
    text = src.text
    isempty(text) && return Violation[]
    k = length(src.chars)
    while k ≥ 1 && (src.chars[k] == '\n' || src.chars[k] == '\r')
        k -= 1
    end
    tail = String(src.chars[(k + 1):end])
    tail == nl(src) && return Violation[]
    from = k + 1
    return [viol(src,
                 EOFLINE,
                 from,
                 "文件末尾只留一个换行",
                 fix = nl(src),
                 span = from:length(src.chars))]
end


#= docstring 与它修饰的定义之间不留空行 =#
"""
    rndocattach(src::Src)

Report a docstring separated from its definition by blank lines
"""
function rndocattach(src::Src)
    out = Violation[]
    for it ∈ topitems(src)
        it.start == it.anchor && continue
        stop = docend(src, it.start)
        stop + 1 == it.anchor && continue
        it.anchor > length(src.lines) && continue
        all(i -> isblank(src, i), (stop + 1):(it.anchor - 1)) || continue
        from = src.lines[stop].stop + 1
        to   = src.lines[it.anchor].start - 1
        push!(out, viol(src, DOCATTACH, from, "docstring 紧贴定义，中间不留空行",
                        fix = nl(src), span = from:to))
    end
    return out
end


const BIGKIND = (:function, :macro, :struct, :type, :module)


#= 不写 function 的单行函数：这种定义之间不查空行 =#
"""
    isshortfun(src::Src, it::NamedTuple)

Test whether an item is a one-line definition written without `function`
"""
function isshortfun(src::Src, it::NamedTuple)
    it.kind === :function || return false
    it.stop == it.anchor || return false
    return !startswith(lstrip(mline(src, it.anchor)), "function")
end


#= 两个顶层定义之间该空几行：结构体之间 3 行，其余定义之间 2 行；
#  只要有一头是不写 function 的短定义，前后空几行都行，一个空行没有也行 =#
"""
    gapwant(src::Src, a::NamedTuple, b::NamedTuple)

Return how many blank lines two neighbouring definitions want between them

结构体之间 3 行，其余定义之间 2 行；只要有一头是不写 `function` 的短定义就随意，
`module` 头后面也随意。返回 0 表示这条不查。
"""
function gapwant(src::Src, a::NamedTuple, b::NamedTuple)
    (isshortfun(src, a) || isshortfun(src, b)) && return 0
    a.kind === :module && return 0          # module 头后面紧接着写什么都行
    (a.kind === :struct && b.kind === :struct) && return 3
    (a.kind === :function || b.kind === :function) && return 2
    (a.kind ∈ BIGKIND || b.kind ∈ BIGKIND) && return 2
    return 0
end


#= 顶层定义之间：结构体之间空 3 行，function 之前空 2 行，单行函数之间随意 =#
"""
    rnblanktoplevel(src::Src)

Report top-level definitions that do not have the blank lines the rules ask for
"""
function rnblanktoplevel(src::Src)
    out   = Violation[]
    items = topitems(src)
    for k ∈ 1:(length(items) - 1)
        a    = items[k]
        b    = items[k + 1]
        want = gapwant(src, a, b)
        want == 0 && continue
        gap  = b.start - a.stop - 1
        gap == want && continue
        if gap ≤ 0
            #= 两条定义紧挨着，一个空行都没有：只在后一条前面插空行 =#
            ci = src.lines[max(b.start, 1)].start
            push!(out, viol(src, BLANKTOP, ci, "这里该空 $want 行，现在 0 行",
                            fix = nl(src)^(want + 1), span = ci:(ci - 1)))
            continue
        end
        all(i -> isblank(src, i), (a.stop + 1):(b.start - 1)) || continue
        from = src.lines[a.stop].stop + 1
        to   = src.lines[b.start].start - 1
        push!(out, viol(src, BLANKTOP, from, "这里该空 $want 行，现在 $gap 行",
                        fix = nl(src)^(want + 1), span = from:to))
    end
    return out
end


register!(Rule(INDENTTAB, "缩进不用制表符", "docs/code-style.md § 对齐", :error, true, rnindenttab))
register!(Rule(BLANKMAX, "连续空行上限", "docs/code-style.md § 空行", :error, true, rnblankmax))
register!(Rule(DOCATTACH,
               "docstring 紧贴定义",
               "docs/code-style.md § 空行",
               :error,
               true,
               rndocattach))
register!(Rule(BLANKTOP, "顶层空行", "docs/code-style.md § 空行", :error, true, rnblanktoplevel))
