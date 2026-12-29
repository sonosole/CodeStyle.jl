# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   修正引擎：把一批带 span 的修法拼回文本
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  span 是字符下标，不是字节，因此 Unicode 标识符也算得准；
#  从后往前拼，前面的下标就不会因为长度变化而失效
#  同一次调用里若两条修法重叠，只保留靠后那条，宁少改不乱改
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


"""
    splicechars!(chars::Vector{Char}, a::Int, b::Int, repl::Vector{Char})

Replace `chars[a:b]` with `repl` in place, `b < a` meaning a pure insertion at `a`
"""
function splicechars!(chars::Vector{Char}, a::Int, b::Int, repl::Vector{Char})
    if b ≥ a
        deleteat!(chars, a:b)
    end
    for (k, c) ∈ enumerate(repl)
        insert!(chars, a + k - 1, c)
    end
    return chars
end


"""
    applyfixes(text::String, vs::Vector{Violation})

Rewrite `text` by every fix in `vs` and return the new text plus how many were applied

Fixes are spliced back to front so the earlier character indices stay valid; when two
fixes overlap only the later one is applied, so one bad rule cannot scramble a file twice.

!!! note
    这条只认字符下标，因此整库都是 Unicode 标识符也算得准；返回的第二个值是真正
    落地的条数，调用方据此判断这一轮还有没有改动
"""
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
