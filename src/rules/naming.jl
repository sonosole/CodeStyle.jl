# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   命名：文件名 kebab、函数连写、Unicode 堆叠、TODO 优先级
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  文件名与函数名改起来会牵动 include 与调用点，一律只报不改；
#  Unicode 堆叠只卡规范里点名的那条红线：组合符与上下标同现，
#  下标 / 上标 / 组合符按码位区间判定，不去碰 Base 的内部枚举
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const FILEKEBAB = Symbol("filename-kebab")
const NAMESNAKE = Symbol("name-snake")
const UNISTACK  = Symbol("unicode-stack")
const TODOPRIO  = Symbol("todo-priority")

const IDPAT = r"[\p{L}_][\p{L}\p{N}_\p{Mn}\p{Mc}\p{No}\p{Lm}]*"
"""
    PRIOS

Hold the priority emoji a `TODO:` may start with
"""
const PRIOS = ('🚀', '🚗', '🚶')
const PRIOMSG = "TODO 后面标优先级：🚀 马上 / 🚗 尽快 / 🚶 不急"


"""
    iscombchar(c::Char)

Test whether `c` is a combining mark
"""
iscombchar(c::Char) = '\u0300' ≤ c ≤ '\u036F'
"""
    issubchar(c::Char)

Test whether `c` is a subscript character
"""
issubchar(c::Char)  = '\u2080' ≤ c ≤ '\u209C' || c == 'ⱼ'
"""
    issupchar(c::Char)

Test whether `c` is a superscript character
"""
issupchar(c::Char)  = '\u2070' ≤ c ≤ '\u207F'


"""
    rnfilenamekebab(src::Src)

Report a source file whose name is not lowercase kebab-case

入口文件按模块名命名，`CodeStyle.jl` 这种首字母大写是合规的，所以只查普通源文件。
"""
function rnfilenamekebab(src::Src)
    out  = Violation[]
    any(it -> it.kind === :module, topitems(src)) && return out
    stem = basename(src.path)
    endswith(stem, ".jl") && (stem = stem[1:(end - 3)])
    (occursin('_', stem) || any(isuppercase, stem)) || return out
    return [viol(src,
                 FILEKEBAB,
                 1,
                 "文件名全小写、用连字符分词：$(lowercase(replace(stem, '_' => '-'))).jl")]
end


#= 下划线多到一个程度（≥2 个）且名字够长（> 9 字符）就没法避免，不再提示 =#
"""
    snakeok(n::AbstractString)

Test whether a name carries so many underscores that they cannot be avoided
"""
function snakeok(n::AbstractString)
    return count('_', n) ≥ 2 && length(n) > 9
end


"""
    rnnamesnake(src::Src)

Report a function name that still carries underscores
"""
function rnnamesnake(src::Src)
    out = Violation[]
    for it ∈ finddefs(src)
        n = it.name
        length(n) < 2 && continue
        startswith(n, "_") && (n = chop(n; head = 1, tail = 0))
        occursin('_', n) || continue
        snakeok(n) && continue
        r = src.lines[it.anchor]
        push!(out, viol(src, NAMESNAKE, r.start, "函数名连写、不用下划线：$(it.name)"))
    end
    return out
end


"""
    rnunicodestack(src::Src)

Report an identifier that stacks combining marks with subscripts or superscripts
"""
function rnunicodestack(src::Src)
    out  = Violation[]
    seen = Set{String}()
    for i ∈ 1:length(src.lines)
        for (a, b, m) ∈ charmatches(IDPAT, mline(src, i))
            m ∈ seen && continue
            push!(seen, m)
            any(iscombchar, m) || continue
            (any(issubchar, m) || any(issupchar, m)) || continue
            ci = src.lines[i].start + a - 1
            push!(out, viol(src, UNISTACK, ci, "标识符不堆叠符号类别：$m"))
        end
    end
    return out
end


"""
    rntodoprio(src::Src)

Report a `TODO:` comment that does not start with a priority emoji
"""
function rntodoprio(src::Src)
    out = Violation[]
    for i ∈ 1:length(src.lines)
        c = src.lcmt[i]
        c == 0 && continue                      # 这一行没有行注释
        ov = ovec(src, i)
        s  = String(ov)
        for m ∈ eachmatch(r"TODO:\s*(\S*)", s)
            a = charcol(s, m.offset)
            a < c - src.lines[i].start + 1 && continue    # 命中在注释之前，是代码或字符串
            prio = String(m.captures[1])
            ok   = !isempty(prio) && first(prio) ∈ PRIOS
            ok && continue
            push!(out, viol(src, TODOPRIO, src.lines[i].start + a - 1, PRIOMSG))
        end
    end
    return out
end


register!(Rule(FILEKEBAB,
               "文件名 kebab-case",
               "docs/code-style.md § 代码源文件命名",
               :warn,
               false,
               rnfilenamekebab))
register!(Rule(NAMESNAKE, "函数名连写", "docs/code-style.md § 函数名", :warn, false, rnnamesnake))
register!(Rule(UNISTACK,
               "Unicode 不堆叠",
               "docs/code-style.md § Unicode 标识符的使用边界",
               :warn,
               false,
               rnunicodestack))
register!(Rule(TODOPRIO,
               "TODO 带优先级",
               "docs/code-style.md § TODO: 语义",
               :info,
               false,
               rntodoprio))
