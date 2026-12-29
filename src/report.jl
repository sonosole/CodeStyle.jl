# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   报告：把违规印成「文件:行:列 + 规则 + 文档出处 + 那行代码」
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  出处分三层：哪一行的哪个字符，哪条规则，规则出自规范的哪一节
#  只要有一处还违规，终端里就能一路点到 docs 里对应的那一句
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


const SEVMARK = Dict(:error => "✗", :warn => "!", :info => "·")

#= 三个层级各一个颜色：红 error、黄 warn、蓝 info；管道里自动退成纯文本 =#
const SEVCOLOR = Dict(:error => "\e[31m", :warn => "\e[33m", :info => "\e[34m")
const COLOROFF = "\e[0m"


function coloron(io::IO)
    haskey(ENV, "NO_COLOR") && return false
    io isa Base.TTY && return true
    return get(ENV, "CLICOLOR_FORCE", "") ∈ ("1", "true")
end


function paint(io::IO, sev::Symbol, s::AbstractString)
    coloron(io) || return s
    return SEVCOLOR[sev] * s * COLOROFF
end


function sevname(sev::Symbol)
    sev === :error && return "error"
    sev === :warn  && return "warn "
    return "info "
end


#= 一条违规印三行：位置 + 错因 + 出处 / 那行源码 / 怎么改 =#
function showviol(io::IO,
                  v::Violation,
                  text::String;
                  numw::Int = 2)
    r     = ruleof(v.rule)
    title = r === nothing ? string(v.rule) : r.title
    sect  = r === nothing ? "" : "（" * r.sect * "）"
    sev   = r === nothing ? :warn : r.sev
    println(io, paint(io, sev, SEVMARK[sev]), " ", v.path, " ", title, " ", sect)
    src  = parsesrc(v.path, text)
    i    = clamp(v.line, 1, length(src.lines))
    code = rline(src, i)
    println(io, "  ", lpad(i, numw), " │ ", code)
    println(io, "  ╵ ", paint(io, sev, v.msg))
    return nothing
end



#= 汇总一行：error / warn / info 各几处 =#
function iserror(v::Violation)
    r = ruleof(v.rule)
    return r !== nothing && r.sev === :error
end


#= 只要警告 =#
function iswarn(v::Violation)
    r = ruleof(v.rule)
    return r !== nothing && r.sev === :warn
end


#= 末尾汇总套一圈框：框宽跟着内容走，颜色码不参与量宽 =#
function sumbox(io::IO,
                total::Int,
                nerr::Int,
                nwrn::Int,
                ninf::Int)
    plain = "合计 $total 处：error $nerr / warn $nwrn / info $ninf"
    edge  = "━"^(widths(plain) + 2)
    println(io, "┍", edge, "┑")
    println(io, "│ 合计 ", total, " 处：",
            paint(io, :error, "error $nerr"), " / ",
            paint(io, :warn, "warn $nwrn"), " / ",
            paint(io, :info, "info $ninf"), " │")
    println(io, "┕", edge, "┙")
    return nothing
end


function report(vs::Vector{Violation},
                nfix::Int;
                file::String = "",
                quiet::Bool = false)
    quiet && return vs
    if isempty(vs)
        nfix > 0 && println("✓ ", file, " 已自动修正 ", nfix, " 处")
        return vs
    end
    println("── ", isempty(file) ? "检查结果" : file, " ──")
    cache = Dict{String, String}()
    numw  = maximum(v -> ndigits(v.line), vs)
    for v ∈ vs
        text = get!(cache, v.path) do
            isfile(v.path) ? read(v.path, String) : ""
        end
        showviol(stdout, v, text; numw = numw)
    end
    nfix > 0 && println("  已自动修正 ", nfix, " 处")
    nerr = count(v -> iserror(v), vs)
    nwrn = count(v -> iswarn(v), vs)
    ninf = length(vs) - nerr - nwrn
    sumbox(stdout, length(vs), nerr, nwrn, ninf)
    return vs
end
