# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   修正引擎：把一批带 span 的修法拼回文本
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  span 是字符下标，不是字节，因此 Unicode 标识符也算得准；
#  从后往前拼，前面的下标就不会因为长度变化而失效
#  同一次调用里若两条修法重叠，只保留靠后那条，宁少改不乱改
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


function splicechars!(chars::Vector{Char},
                      a::Int,
                      b::Int,
                      repl::Vector{Char})
    if b ≥ a
        deleteat!(chars, a:b)
    end
    for (k, c) ∈ enumerate(repl)
        insert!(chars, a + k - 1, c)
    end
    return chars
end


function applyfixes(text::String, vs::Vector{Violation})
    items = [(v.span, collect(something(v.fix, ""))) for v ∈ vs if !isnothing(v.fix)]
    isempty(items) && return text, 0
    sort!(items; by = x -> first(x[1]), rev = true)
    chars = collect(text)
    limit = typemax(Int)
    done  = 0
    for (sp, repl) ∈ items
        a, b = first(sp), last(sp)
        if b < a
            a ≥ limit && continue
        else
            b ≥ limit && continue
        end
        splicechars!(chars, a, b, repl)
        limit = a
        done += 1
    end
    return String(chars), done
end
