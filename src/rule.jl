# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   规则与违规：一条规则的元数据 + 一次命中的出处与修法
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  Violation 只记「哪里错了、怎么改」，标题与出处留给报告时查表，
#  这样规则函数不必自报家门，也不会和注册表循环依赖
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    Violation(rule, path, line, col, msg, fix, span)

Return one finding: what is wrong, where it is, and how to rewrite it

`fix` is `nothing` when the rule can only report, and `span` is a character range where
`1:0` means a pure insertion. 标题与出处不放在这里，报告时按 `rule` 查表取。
"""
struct Violation
    rule :: Symbol                  # 规则 id
    path :: String                  # 出处的第一层：文件
    line :: Int                     # 出处的第二层：行
    col  :: Int                     # 出处的第三层：列
    msg  :: String                  # 说清「错在哪、该怎样」
    fix  :: Union{Nothing, String}  # nothing 表示只能报不能改
    span :: UnitRange{Int}          # 字符下标区间，1:0 表示纯插入
end



"""
    Rule(id, title, sect, sev, fixable, run)

Return one rule: its id, its Chinese title, the document section it comes from, its
severity, whether it may rewrite code, and the function that scans a `Src`

`run` 只返回裸违规，出处由 `viol` 补齐，规则函数不必自报家门。
"""
struct Rule
    id      :: Symbol
    title   :: String    # 中文短名，报告里显示
    sect    :: String    # 出处：docs 文档 + 小节
    sev     :: Symbol    # :error / :warn / :info
    fixable :: Bool
    run     :: Function  # (src::Src) -> Vector{Violation}
end


"""
    RULES

Hold the code rules in registration order, which is also run order
"""
const RULES   = Rule[]
"""
    MDRULES

Hold the markdown rules in registration order, which is also run order
"""
const MDRULES = Rule[]

#= 规则筛选：nothing 表示全用，Symbol 表示一条，向量表示一组 =#
"""
    OnlySpec

Alias for the `only` argument: `nothing` for every rule, one `Symbol`, or a vector of them
"""
const OnlySpec = Union{Nothing, Symbol, AbstractVector{Symbol}}

#= 行区间筛选：nothing 表示整文件，否则只认落在这些区间里的行 =#
"""
    SpanSpec

Alias for the line filter: `nothing` for the whole file, otherwise `(first, last)` pairs
"""
const SpanSpec = Union{Nothing, Vector{Tuple{Int, Int}}}


"""
    register!(r::Rule)

Append a code rule to `RULES`
"""
function register!(r::Rule)
    push!(RULES, r)
    return r
end


"""
    registermd!(r::Rule)

Append a markdown rule to `MDRULES`
"""
function registermd!(r::Rule)
    push!(MDRULES, r)
    return r
end


"""
    ruleof(id::Symbol)

Look a rule up by id in both tables, `nothing` when no rule carries that id
"""
function ruleof(id::Symbol)
    for r ∈ RULES
        r.id === id && return r
    end
    for r ∈ MDRULES
        r.id === id && return r
    end
    return nothing
end


"""
    rules()

Return a copy of the code rule table
"""
function rules()
    return copy(RULES)
end


"""
    mdrules()

Return a copy of the markdown rule table
"""
function mdrules()
    return copy(MDRULES)
end


"""
    pick(rls::Vector{Rule}, only::OnlySpec, skip::Vector{Symbol})

Select the rules to run: `only` narrows to one id or a set, `skip` drops ids
"""
function pick(rls::Vector{Rule}, only::OnlySpec, skip::Vector{Symbol})
    ids = isnothing(only) ? nothing : (only isa Symbol ? (only,) : only)
    sel = isnothing(ids) ? rls : filter(r -> r.id ∈ ids, rls)
    return filter(r -> !(r.id ∈ skip), sel)
end


"""
    selectrules(only::OnlySpec, skip::Vector{Symbol})

Select the code rules a caller asked for
"""
function selectrules(only::OnlySpec, skip::Vector{Symbol})
    return pick(RULES, only, skip)
end


#= 规则的统一出口：把规则函数产出的裸违规补上出处 =#
"""
    viol(src::Src, id::Symbol, ci::Int, msg::String; fix = nothing, span = ci:ci)

Build a `Violation` at character `ci`, filling in the file, the line and the column
"""
function viol(src::Src,
              id::Symbol,
              ci::Int,
              msg::String;
              fix::Union{Nothing, String} = nothing,
              span::UnitRange{Int} = (ci:ci))
    line, col = at(src, ci)
    return Violation(id, src.path, line, col, msg, fix, span)
end
