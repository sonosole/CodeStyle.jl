# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   规则与违规：一条规则的元数据 + 一次命中的出处与修法
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  Violation 只记「哪里错了、怎么改」，标题与出处留给报告时查表，
#  这样规则函数不必自报家门，也不会和注册表循环依赖
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


struct Violation
    rule :: Symbol                  # 规则 id
    path :: String                  # 出处的第一层：文件
    line :: Int                     # 出处的第二层：行
    col  :: Int                     # 出处的第三层：列
    msg  :: String                  # 说清「错在哪、该怎样」
    fix  :: Union{Nothing, String}  # nothing 表示只能报不能改
    span :: UnitRange{Int}          # 字符下标区间，1:0 表示纯插入
end



struct Rule
    id      :: Symbol
    title   :: String    # 中文短名，报告里显示
    sect    :: String    # 出处：docs 文档 + 小节
    sev     :: Symbol    # :error / :warn / :info
    fixable :: Bool
    run     :: Function  # (src::Src) -> Vector{Violation}
end


const RULES   = Rule[]
const MDRULES = Rule[]

#= 规则筛选：nothing 表示全用，Symbol 表示一条，向量表示一组 =#
const OnlySpec = Union{Nothing, Symbol, AbstractVector{Symbol}}

#= 行区间筛选：nothing 表示整文件，否则只认落在这些区间里的行 =#
const SpanSpec = Union{Nothing, Vector{Tuple{Int, Int}}}


function register!(r::Rule)
    push!(RULES, r)
    return r
end


function registermd!(r::Rule)
    push!(MDRULES, r)
    return r
end


function ruleof(id::Symbol)
    for r ∈ RULES
        r.id === id && return r
    end
    for r ∈ MDRULES
        r.id === id && return r
    end
    return nothing
end


function rules()
    return copy(RULES)
end


function mdrules()
    return copy(MDRULES)
end


function pick(rls::Vector{Rule}, only::OnlySpec, skip::Vector{Symbol})
    ids = isnothing(only) ? nothing : (only isa Symbol ? (only,) : only)
    sel = isnothing(ids) ? rls : filter(r -> r.id ∈ ids, rls)
    return filter(r -> !(r.id ∈ skip), sel)
end


function selectrules(only::OnlySpec, skip::Vector{Symbol})
    return pick(RULES, only, skip)
end


#= 规则的统一出口：把规则函数产出的裸违规补上出处 =#
function viol(src::Src,
              id::Symbol,
              ci::Int,
              msg::String;
              fix::Union{Nothing, String} = nothing,
              span::UnitRange{Int} = (ci:ci))
    line, col = at(src, ci)
    return Violation(id, src.path, line, col, msg, fix, span)
end
