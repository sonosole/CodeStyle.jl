#= audit-corpus.jl —— 拿 43 条刁钻语料回归「自动修正只动空白、不动语义」

这是本库最要紧的一条自证：`correct = true` 是要拿去改别人仓库的，所以改完的语法树
必须和改之前一模一样。本脚本把最容易踩坑的写法（有理数 `1//2`、矩阵字面量分列、
`-->` 长算子、`MIME"text/plain"()`、十六进制浮点指数、宏后负号、`$dimension (…)` ……）
逐条写成文件，让库去改，再比 `Meta.parseall` 前后的树。

怎么跑（在本仓库根目录下）：

    julia --project=. examples/audit-corpus.jl

依赖：只用本库自身，不装第三方包、不联网；语料写在系统临时目录里，跑完即删。

输出怎么读：正常只有一行

    语料 43 条，问题 0 条

「语法树变了」＝真 bug，下面会打印原始文本与改后文本的对照；
「改完仍报可修违规」＝规则之间没收敛，改完自己还认为自己该改。
有任何一条问题，脚本以退出码 1 结束，可以挂到 CI 上。

想加语料就在下面照 `@case "名字" raw"""…"""` 的格式追加一条，名字会成为临时文件名。
=#


using CodeStyle

#= 有意改语义表示的六条规则不进这个比对：`!=`→`≠` 换的是 Symbol、
#  `x === nothing`→`isnothing(x)` 换的是函数、关键字参数简写删掉了 `= name`、
#  docstring 三条动的是字符串内容与挂载位置。名单由库自己给出，不在这里抄一遍 =#
const SKIPR = collect(CodeStyle.SEMANTIC)


"""
    collectcase(cases::Vector{Pair{String, String}}, name::String, body::String)

Append one corpus entry, keeping the order in which the file declares them
"""
collectcase(cases::Vector{Pair{String, String}}, name::String, body::String) =
    push!(cases, name => body)


const CASES = Pair{String, String}[]


"""
    @case name body

Register one corpus entry under `name`
"""
#= 语料体有两种写法：`raw"""…"""` 直接给字符串，`(s = DQ * …)` 拼一个命名元组，
#  所以形参只能标 `Any` =#
macro case(name::String, body::Any)
    return :(collectcase(CASES, $name, $(esc(body))))
end


#= 比语法树用库里的 `CodeStyle.sameast`：`Expr` 的 `==` 是同一性比较，
#  得自己递归比 head 与 args，逐层剔掉行号节点（改空白当然会动行号） =#
const sameast = CodeStyle.sameast


"""
    parsable(body::String)

Test whether one corpus entry parses cleanly on its own
"""
parsable(body::String) = !isnothing(CodeStyle.astof(body))


const DQ = "\"\"\""

# ── 数字字面量 ─────────────────────────────────────────────────────────
@case "float-exp" raw"""x = 1e-5
y = 1E-5
z = 1f-5
w = 0x1p-3
v = 0x1.8p3
t = 1.5e+10
u = 2.5E-3
s = 1_000_000
r = 0b1010
q = 0o777
p = 1.0f-10
"""

# ── 区间、广播、幂 ─────────────────────────────────────────────────────
@case "ranges" raw"""a = 1:2:10
b = 2:-1:1
c = 1.0:0.5:2.0
d = x .- 1
e = x .^ 2
f = x .+ y .* z
g = (1:3) .^ 2
h = x^-1
i = 2^x
"""

# ── adjoint 与字符字面量 ───────────────────────────────────────────────
@case "adjoint" raw"""y = A' * x
z = A'' * x
w = f'(x)
c = 'a'
q = [1 2; 3 4]'
cs = string('x', 'y')
"""

# ── 中缀写法：`isa (T)` 不是「调用前多空格」 ───────────────────────────
@case "infix-words" raw"""y = x isa (Tuple{Symbol, Int} where Int)
z = a in (1:3)
w = x isa(Int)
"""

# ── 展开与有理数 ───────────────────────────────────────────────────────
@case "splat" raw"""f(xs...)
g(; kw...)
h(1, xs...)
m = (xs...,)
n = 1//2
o = x // 2
"""

# ── 类型与 where ───────────────────────────────────────────────────────
@case "types" raw"""const S = Dict{String, Vector{Int}}()
u = Union{Int, Nothing}
v = Tuple{Vararg{Int}}
w = AbstractArray{T, N} where {T, N}

function f(x::T) where {T<:Real}
    return x
end

function g(::Type{A}) where {A>:Nothing}
    return nothing
end

function k(x::AbstractArray{T, N}) where {T, N}
    return size(x, N)
end
"""

# ── 三元 ───────────────────────────────────────────────────────────────
@case "ternary" raw"""a = x > 0 ? x : -x
b = x > 0 ? (x) : (y > 0 ? y : z)
c = ok ? f(1) : g(2)
"""

# ── 推导式 ─────────────────────────────────────────────────────────────
@case "compr" raw"""s = [i^2 for i in 1:3]
t = [f(x) for x in xs if x > 0]
u = sum(x^2 for x in xs)
v = (i => i^2 for i in 1:3)
w = [x => y for x in a for y in b]
"""

# ── do 块 ──────────────────────────────────────────────────────────────
@case "doblock" raw"""open("f.txt") do io
    write(io, "x")
end

map(xs) do x
    x + 1
end

f() do
end
"""

# ── let 与续行 ─────────────────────────────────────────────────────────
@case "let" raw"""let a = 1, b = 2
    c = a +
        b
    println(c)
end

d = a +
    b +
    c
e = a +
    b
"""

# ── quote 与宏 ─────────────────────────────────────────────────────────
@case "quote" raw"""ex = :(a + b)
ey = :(x .+ 1)
eq = quote
    a + b
end
@test x == 1
@time f()
@inbounds A[i]
@views A[:, 1]
@assert x > 0 "msg"
y = @. a + b
@. z = x^2
"""

# ── 字符串宏与 var ─────────────────────────────────────────────────────
@case "strmacro" raw"""p = raw"a\b"
r = r"^\d+$"
b = b"abc"
n = var"#foo"
m = r"a{2,3}"
cmd = `ls -l`
"""

# ── ccall ──────────────────────────────────────────────────────────────
@case "ccall" raw"""c = ccall((:pow, "libm"), Cdouble, (Cdouble, Cdouble), 2.0, 3.0)
d = ccall(:jl_gc_collect, Cvoid, ())
"""

# ── 复合赋值 ───────────────────────────────────────────────────────────
@case "compound" raw"""x += 1
y .+= 1
z ⊻= 1
w |= 2
v &= 3
u <<= 1
t >>= 2
s ^= 3
r .-= 4
"""

# ── @kwdef 与结构体对齐 ────────────────────────────────────────────────
@case "kwdef" raw"""Base.@kwdef struct S
    a :: Int    = 1
    bb :: String = "x"
end

mutable struct Arc{D, I}
    next :: D  # state
    i    :: I  # label
    function Arc(d::D, i::I) where {D, I}
        new{D, I}(d, i)
    end
end
"""

#= 成列但留白更多的结构体（真实库里极常见）：`::` 与 `#` 各自成一列就算合规，
#  不许按「最短留白」把它整块往左挤 =#
@case "structalign" raw"""struct Note
    midi  :: Int16          # 音高，MIDI 号
    onset :: Float32        # 起点（拍）
    beats :: Float32        # 时值（拍）
    vel   :: Float32        # 力度（0–1，线性幅度系数）
end
"""

# ── 运算符当函数名 ─────────────────────────────────────────────────────
@case "opname" raw"""⊗(a, b) = a * b
Base.:+(a::T, b::T) where T = a + b
Base.:≠(a::T, b::T) where T = a != b
∪(a, b) = a
ˡᶜᵖʳᵉᶠⁱˣ(::Int, y::S) where S <: AbstractString = y
"""

#= 运算符后面贴下标字母就是一个名字（Accessors 的测试里就有 `==ₜ`）：
#  照二元运算补空格会把它劈成两半，语义直接崩。 =#
@case "opword" raw"""==ₜ(_, _) = false
==ₜ(x::T, y::T) where T = x == y
≤ₜ(a, b) = a ≤ b
"""

# ── 元组与调用 ─────────────────────────────────────────────────────────
@case "tuple" raw"""a = (1, 2)
b = (x = 1, y = 2)
c = (; x = 1)
d = (1,)
e = f(1, 2,)
g = (a, b) -> a + b
h = x -> -x
"""

# ── 关键字参数 ─────────────────────────────────────────────────────────
@case "kwcall" raw"""f(x; a = 1)
g(; b = 2)
h(a, b; c = c, d = 3)
k(; kwargs...)
m(x) = x
n(x)::Int = x
"""

# ── 签名长短 ───────────────────────────────────────────────────────────
@case "signature" raw"""function WFST(::N, ::N, ::I, ::O, ::W) where {N, I, O, W}
    return nothing
end

function longer(a::AbstractVector{Int}, b::AbstractMatrix{Float64}, c::Dict{String, Any}, d::Int)
    return a, b, c, d
end

function longer(a::AbstractVector{Int},
                b::AbstractMatrix{Float64},
                c::Dict{String, Any},
                d::Int)
    return a, b, c, d
end
"""

# ── 调用拆行 ───────────────────────────────────────────────────────────
@case "callsplit" raw"""out = f(a,
    b,
    c)
g(
    a,
    b,
)
h(a, # 说明
    b)
"""

# ── 字符串里的 tab、井号、井号注释 ─────────────────────────────────────
@case "strings" raw"""s = "a\tb"
t = "a	real tab"
u = "a # not comment"
v = '#'
w = 1 # real comment with = and ,
"""

# ── 含 tab 与行尾空格的多行字符串 ──────────────────────────────────────
@case "triplestr" (s = DQ * "\n" *
                         "    第一行   \n" *
                         "    第二行\t\n" *
                         "    " * DQ * "\n" *
                         "function f()\n    return s\nend\n")

# ── docstring ──────────────────────────────────────────────────────────
@case "docstring" (DQ * "\n    f(x)\n\n说明里带代码：\n\n```julia\nx = 1\ny = f(x)\n```\n" * DQ * "\n" *
                   "function f(x)\n    return x\nend\n" * "\n" *
                   DQ * "\n    g(x)\n\n另一段。\n" * DQ * "\n" *
                   "g(x) = x\n")

# ── 链式比较 ───────────────────────────────────────────────────────────
@case "chained" raw"""ok = 0 < x <= 10 && y > 2
bad = x != y || x !== nothing
"""

# ── begin / end 下标 ───────────────────────────────────────────────────
@case "beginend" raw"""a = A[begin + 1:end - 1]
b = A[begin:end]
c = A[end]
"""

# ── Unicode 运算符 ─────────────────────────────────────────────────────
@case "unicodops" raw"""a = x ⊗ y
b = x ⊕ y
c = x ⋅ y
d = f ∘ g
e = x ∈ s
f2 = √x
h = x̃ + 1
i = 10⁻³
j = x ≠ y
"""

# ── 负号 ───────────────────────────────────────────────────────────────
@case "negatives" raw"""a = -1
b = -x
c = 2 - -1
d = x .- -1
e = f(-1, -2)
g = [-1, -2]
h = x - 1
i = a * -b
"""

# ── import / export ────────────────────────────────────────────────────
@case "imports" raw"""using Test
import Base: +, -, show
import Base: (==)
export foo
export bar
"""

# ── 模块 ───────────────────────────────────────────────────────────────
@case "moduleblock" raw"""module M

# 说明
const A = 1

function f()
    return A
end

export f

end
"""

# ── 横幅文件 ───────────────────────────────────────────────────────────
@case "bannerfile" ("# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑\n" *
                    "#   小标题\n" *
                    "# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥\n" *
                    "#   一句话说明\n" *
                    "# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙\n\n" *
                    DQ * "\n    f(x)\n\nReturn x\n\n# Example\n```julia\njulia> f(1)\n1\n```\n" * DQ * "\n" *
                    "function f(x)\n    return x + 1\nend\n\n\n" *
                    "#= 顶层的块注释 =#\nconst B = 2\n")

# ── try / catch ────────────────────────────────────────────────────────
@case "trycatch" raw"""try
    f()
catch err
    @warn "boom" err
finally
    g()
end
"""

# ── @enum ──────────────────────────────────────────────────────────────
@case "enum" raw"""@enum Color red = 1 blue = 2
@enum Size small = 1
"""

# ── 单行 if / while ────────────────────────────────────────────────────
@case "onelineif" raw"""if x > 0; y = 1; end
while x < 3; x += 1; end
for i in 1:3; f(i); end
"""

# ── callable 结构体 ────────────────────────────────────────────────────
@case "callable" raw"""struct Wrap
    f
end

(h::Wrap)(x) = h.f(x)

function (w::Wrap)(x, y)
    return w.f(x, y)
end
"""

# ── 抽象类型 ───────────────────────────────────────────────────────────
@case "abstracttype" raw"""abstract type AbstractFoo end
abstract type AbstractBar{T} <: AbstractFoo end
primitive type MyBool 8 end
"""

# ── 广播赋值 ───────────────────────────────────────────────────────────
@case "bcast" raw"""a .= b .+ c
d .-= e
f .= g .^ 2
h .= i .* j
"""

# ── 插值 ───────────────────────────────────────────────────────────────
@case "interp" raw"""s = "值 $(x + 1) 结束"
t = :($x)
u = :(f($(a), b))
"""

# ── 并列乘法 ───────────────────────────────────────────────────────────
@case "juxt" raw"""z = 2x
w = 2(x)
m = 3im * x
"""

# ── 矩阵字面量 ─────────────────────────────────────────────────────────
@case "matlit" raw"""A = [1 2; 3 4]
B = A[1, 2]
Cx = [1, 2][1]
D = [1; 2]
E = [1 2
     3 4]
"""

# ── 行尾注释长度不一（对齐用） ─────────────────────────────────────────
@case "trailcmt" raw"""a = 1  # 一
bb = 22  # 二二
ccc = 333  # 三三三
"""

# ── 连续赋值（对齐用） ─────────────────────────────────────────────────
@case "assigns" raw"""a = 1
bb = 22
ccc = 333

d = f(1)
ee = f(22)
"""

# ── missing / nothing / NaN ────────────────────────────────────────────
@case "missing" raw"""x = missing
y = nothing
z = NaN
ok = x === nothing
no = y !== nothing
"""

# ── 空文件与纯注释 ─────────────────────────────────────────────────────
@case "emptyish" "# 只有注释\n"
@case "blankonly" "\n\n"

# ── 判定与报告 ─────────────────────────────────────────────────────────
"""
    runcorpus(cases::Vector{Pair{String, String}})

Run every corpus entry through the fixer and return what went wrong
"""
function runcorpus(cases::Vector{Pair{String, String}})
    bad = String[]
    dir = mktempdir()
    for (name, body) ∈ cases
        if !parsable(body)
            push!(bad, "语料本身不合法：$name")
            continue
        end
        p = joinpath(dir, "case-" * name * ".jl")
        write(p, body)
        checkfile(p; correct = true, skip = SKIPR, quiet = true)
        got = read(p, String)
        if !sameast(CodeStyle.astof(body), CodeStyle.astof(got))
            push!(bad, "语法树变了：$name\n--- 原\n$body\n--- 改后\n$got")
        end
        rest = [v for v ∈ checkfile(p; skip = SKIPR, quiet = true) if !isnothing(v.fix)]
        isempty(rest) && continue
        ids = join(sort!(unique(String.(getfield.(rest, :rule)))), ", ")
        push!(bad, "改完仍报可修违规：$name → " * ids)
    end
    rm(dir; recursive = true, force = true)
    return bad
end


const BAD = runcorpus(CASES)

println("语料 $(length(CASES)) 条，问题 $(length(BAD)) 条")
for b ∈ BAD
    println("\n=== ", b)
end
isempty(BAD) || exit(1)
