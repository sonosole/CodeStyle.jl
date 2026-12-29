using Test
using CodeStyle

# ── 夹具：每个用例一段最小样本，写进临时文件再查 ──────────────────────────

const CASES = [
    #  规则 id                     样本
    ("operator-ascii",  "x = a != b\n"),
    ("space-binary",    "y = a+b\n"),
    ("space-call",      "f (a)\n"),
    ("space-keyword",   "if(a)\n    return 1\nend\n"),
    ("typeanno-space",  "z :: Int = 1\n"),
    ("indent-tab",      "if a\n\treturn 1\nend\n"),
    ("trailing-space",  "x = 1   \n"),
    ("blank-max",       "a = 1\n\n\n\n\nb = 2\n"),
    ("eof-newline",     "x = 1"),
    ("docstring-period", "\"\"\"\n    g()\n\n摘要句。\n\"\"\"\nfunction g()\n    return 1\nend\n"),
    ("name-snake",      "function foo_bar()\n    return 1\nend\n"),
    ("arg-typed",       "function h(x)\n    return x\nend\n"),
    ("line-width",      "x = " * join(1:40, " + ") * "\n"),
    ("struct-align",    "struct P\n    a :: Int\n    bb :: Int\nend\n"),
    ("assign-align",    "a = 1\nbbb = 2\n"),
    ("todo-priority",   "# TODO: 这里要改\nx = 1\n"),
    ("unicode-stack",   "ϵ̂₁ = 1\n"),
    ("nothing-compare", "y = cfg.target === nothing\n"),
]

#= 把样本写进临时文件，交给 body 检查（do 块把函数放在第一个参数） =#
function withfile(body::Function, text::String)
    dir = mktempdir()
    p   = joinpath(dir, "sample.jl")
    write(p, text)
    return body(p)
end


@testset "规则逐个触发" begin
    for (id, text) ∈ CASES
        withfile(text) do p
            vs = checkfile(p; only = Symbol(id), quiet = true)
            @test !isempty(vs)
            @test all(v -> v.rule === Symbol(id), vs)
        end
    end
end


@testset "可修规则修正后再查为空" begin
    for (id, text) ∈ CASES
        isnothing(ruleof(Symbol(id))) && continue
        ruleof(Symbol(id)).fixable || continue
        withfile(text) do p
            checkfile(p; only = Symbol(id), correct = true, quiet = true)
            vs = checkfile(p; only = Symbol(id), quiet = true)
            @test isempty(vs)
        end
    end
end


@testset "判空：单字符保持，多字符换 isnothing" begin
    sp = Symbol("nothing-compare")
    withfile("y = x === nothing\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end
    withfile("y = cfg.target === nothing\n") do p
        vs = checkfile(p; only = sp, quiet = true)
        @test length(vs) == 1
        @test vs[1].fix == "isnothing(cfg.target)"
    end
    withfile("y = names[i] !== nothing\n") do p
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == "y = !isnothing(names[i])\n"
    end
end


@testset "顶层空行：结构体 3 行、函数前 2 行" begin
    sp   = Symbol("blank-toplevel")
    body = "function f()\n    return 1\nend\n\n\n\nfunction g()\n    return 2\nend\n"
    withfile(body) do p
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) ==
              "function f()\n    return 1\nend\n\n\nfunction g()\n    return 2\nend\n"
    end

    #= 一个空行都没有的也要插进去，别因为范围是空的就跳过 =#
    tight = "struct A\n    x::Int\nend\nstruct B\n    y::Int\nend\n"
    withfile(tight) do p
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) ==
              "struct A\n    x::Int\nend\n\n\n\nstruct B\n    y::Int\nend\n"
    end

    #= 不写 function 的单行函数之间不查 =#
    short = "isa1(c::Char) = c == 'a'\nisb1(c::Char) = c == 'b'\n"
    withfile(short) do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end

    #= `end` 当下标用别把函数体提前收掉 =#
    idx = "function t(xs)\n    last = xs[end]\n    part = xs[1:(end - 1)]\n" *
          "    return last, part\nend\n\n\nfunction u()\n    return 2\nend\n"
    withfile(idx) do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end
end


@testset "报告三行：位置 + 出处 / 源码 / 改法" begin
    withfile("x = a != b\n") do p
        log = tempname()
        open(log, "w") do io
            redirect_stdout(io) do
                checkfile(p; only = Symbol("operator-ascii"), quiet = false)
            end
        end
        out   = read(log, String)
        @test occursin("docs/code-style.md", out)
        rows = split(out, "\n"; keepempty = false)
        head = findfirst(r -> occursin("数学符号进代码", r), rows)
        @test !isnothing(head)
        #= 第一行只有「标记 + 文件名 + 错因 +（出处）」，不再重复 路径:行:列 =#
        @test length(collect(eachmatch(r"sample\.jl", rows[head]))) == 1
        @test !occursin("sample.jl:", rows[head])
        @test occursin("§", rows[head])
        @test startswith(rows[head + 1], "  1 │ ")
        @test startswith(rows[head + 2], "  ╵ ")
    end
end


@testset "四级入口" begin
    good = "function g(x::Int)\n    return x + 1\nend\n"
    bad  = "function b(x)\n    return x+y\nend\n"
    dir  = mktempdir()
    write(joinpath(dir, "good.jl"), good)
    write(joinpath(dir, "bad.jl"), bad)

    @test !isempty(checkdir(dir; quiet = true))
    @test !isempty(check(joinpath(dir, "bad.jl"); quiet = true))
    @test isempty(check(joinpath(dir, "good.jl"); quiet = true))

    #= 只查一个函数：另一个函数的问题不该被算进来 =#
    p = joinpath(dir, "two.jl")
    write(p, "function keep(x)\n    return x+y\nend\n\nfunction fixit(x)\n    return x+z\nend\n")
    sp   = Symbol("space-binary")
    once = checkfunction(p, "fixit"; only = sp, quiet = true)
    @test length(once) == 1
    @test once[1].line == 6

    #= 只改一个函数：改完 fixit，keep 的问题必须原样留着 =#
    checkfunction(p, "fixit"; only = sp, correct = true, quiet = true)
    rest = checkfile(p; only = sp, quiet = true)
    @test length(rest) == 1
    @test rest[1].line == 2
end


@testset "markdown 走公式规则" begin
    dir = mktempdir()
    p   = joinpath(dir, "doc.md")
    write(p, "行内公式 \$ x + y \$ 两侧不留空格\n")
    vs = checkdoc(p; quiet = true)
    @test !isempty(vs)
    @test all(v -> occursin("md-", String(v.rule)), vs)
    checkdoc(p; correct = true, quiet = true)
    @test isempty(checkdoc(p; quiet = true))
end


@testset "markdown 方括号与示例不误报" begin
    dir = mktempdir()

    #= 反引号里是故意展示的反例，不算违规 =#
    p1 = joinpath(dir, "a.md")
    write(p1, "禁止写 `\\\\to`，也不要写 `\\\\lambda`\n正文里 \\\\to 才算违规\n")
    v1 = checkdoc(p1; quiet = true)
    @test length(v1) == 1
    @test v1[1].line == 2

    #= 正文里单提一个 $ 字符、下一行也没公式，不当跨行 =#
    p2 = joinpath(dir, "b.md")
    write(p2, "公式 \$ 不带空格这条只看成对出现\n下一行没有公式\n")
    @test isempty(checkdoc(p2; quiet = true))

    #= 真跨行还是要报 =#
    p3 = joinpath(dir, "c.md")
    write(p3, "开头 \$ x +\n y \$ 结尾\n")
    v3 = checkdoc(p3; quiet = true)
    @test any(v -> v.rule === Symbol("md-formula-span"), v3)
end


@testset "markdown 块前后空行" begin
    dir = mktempdir()

    #= 标题贴着上文、表格贴着嘴、代码段夹在中间 =#
    p    = joinpath(dir, "d.md")
    body = join(["上文", "## 小节", "内容", "| a | b |", "| - | - |", "| 1 | 2 |",
                 "后文", "```julia", "x = 1", "```", "尾巴"], "\n") * "\n"
    write(p, body)
    vs = checkdoc(p; quiet = true)
    @test count(v -> v.rule === Symbol("md-blank-heading"), vs) == 2
    @test count(v -> v.rule === Symbol("md-blank-table"), vs) == 2
    @test count(v -> v.rule === Symbol("md-blank-fence"), vs) == 2

    checkdoc(p; correct = true, quiet = true)
    @test isempty(checkdoc(p; quiet = true))
    @test occursin("上文\n\n## 小节\n\n内容", read(p, String))
end


@testset "markdown 汉字两侧空格" begin
    dir = mktempdir()

    #= 汉字与数字、汉字与行内代码之间各空一格，补完要能收敛 =#
    p = joinpath(dir, "e.md")
    write(p, "共3个元素，第2行是`sometext`结尾。\n用`f(x)`调用，共 2 次。\n")
    vs = checkdoc(p; quiet = true)
    @test count(v -> v.rule === Symbol("md-space-number"), vs) == 2
    @test count(v -> v.rule === Symbol("md-space-code"), vs) == 4

    checkdoc(p; correct = true, quiet = true)
    @test isempty(checkdoc(p; quiet = true))
    @test read(p, String) == "共 3 个元素，第 2 行是 `sometext` 结尾。\n用 `f(x)` 调用，共 2 次。\n"

    #= 反引号里是代码，里面的数字不要求空格 =#
    p2 = joinpath(dir, "f.md")
    write(p2, "看 `x1` 这一行\n")
    @test isempty(checkdoc(p2; quiet = true))
end


@testset "横幅：等宽、不超 82、内容不出框" begin
    short = "# ┍" * "━"^20 * "┑"
    mid   = "# ┝" * "━"^20 * "┥"
    bot   = "# ┕" * "━"^20 * "┙"
    withfile(join([short, "#   标题", mid, "#  说明", bot, "", "", "x = 1"], "\n") * "\n") do p
        @test isempty(checkfile(p; quiet = true))

        #= 三行框线不等宽 =#
        write(p, join([short, "#   标题", "# ┝" * "━"^22 * "┥", "#  说明", bot,
                       "", "", "x = 1"], "\n") * "\n")
        @test any(v -> v.rule === Symbol("banner-format"),
                  checkfile(p; quiet = true))

        #= 内容超出框宽 =#
        write(p, join([short, "#   标题", mid, "#  " * "字"^26, bot,
                       "", "", "x = 1"], "\n") * "\n")
        @test any(v -> v.rule === Symbol("banner-width"),
                  checkfile(p; quiet = true))

        #= 框宽超过 82 列 =#
        widetop = "# ┍" * "━"^100 * "┑"
        write(p, join([widetop, "#   标题", "# ┝" * "━"^100 * "┥",
                       "# ┕" * "━"^100 * "┙", "", "", "x = 1"], "\n") * "\n")
        @test any(v -> v.rule === Symbol("banner-width"),
                  checkfile(p; quiet = true))
    end
end


@testset "改完还能跑" begin
    #= 自动修正只许改排版，不许把代码改成另一种意思 =#
    body = "function h1(x)\n  total=x+1\n  return total===nothing ? 0 : total\nend\n"
    withfile(body) do p
        checkfile(p; correct = true, quiet = true)
        txt = read(p, String)
        m   = Module()
        Base.include_string(m, txt, p)
        @test Base.invokelatest(m.h1, 1) == 2
        @test occursin("isnothing(total)", txt)
    end
end


@testset "运算符边界：点算子、复合赋值、当值用" begin
    sp = Symbol("space-binary")
    oa = Symbol("operator-ascii")

    #= 已经合规的写法一律不许改 =#
    keep = join(["a .+ b", "d .*= 2", "e += 1", "count(==('a'), \"sola\")",
                 "f = x.^2", "h = a .== b", "i .+= 1"], "\n") * "\n"
    withfile(keep) do p
        @test isempty(checkfile(p; only = sp, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == keep
    end

    #= 点算子的空格补在点外面，<= 转成 .≤ =#
    withfile("g=x .+y\n") do p
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == "g = x .+ y\n"
    end
    withfile("c .<= 1\n") do p
        checkfile(p; only = [oa, sp], correct = true, quiet = true)
        txt = read(p, String)
        @test txt == "c .≤ 1\n"
        @test Meta.parseall(txt) isa Expr
    end

    #= 当值用的运算符加了空格就编不过，所以既要报也得能修回来 =#
    withfile("count( == ('a'), \"sola\")\n") do p
        checkfile(p; only = sp, correct = true, quiet = true)
        @test isempty(checkfile(p; only = sp, quiet = true))
    end

    #= @. 是宏名：@ 与 . 不拆，@. 后面还要空一格 =#
    md = Symbol("macro-dot-space")
    at = join(["y = @. a+b", "z = @.a+b", "u = @.(a+b)", "q = @."], "\n") * "\n"
    withfile(at) do p
        @test length(checkfile(p; only = sp, quiet = true)) == 3
        @test length(checkfile(p; only = md, quiet = true)) == 2   # `@.` 收尾的那行不管
        checkfile(p; only = [sp, md], correct = true, quiet = true)
        want = join(["y = @. a + b", "z = @. a + b", "u = @. (a + b)", "q = @."], "\n") * "\n"
        @test read(p, String) == want
        @test isempty(checkfile(p; only = [sp, md], quiet = true))
    end

    #= 补空格前后语义必须一样：@.a + b 与 @. a + b 解析到同一个表达式 =#
    for (bad, good) ∈ [("@.(a+b)", "@. (a+b)"), ("@.[1,2]", "@. [1,2]"),
                       ("@.f(x)", "@. f(x)"), ("@.x[1]", "@. x[1]")]
        @test Meta.parse(bad) == Meta.parse(good)
    end
    withfile("f(a, b) = @.a + b\n") do p
        checkfile(p; only = md, correct = true, quiet = true)
        m = Module()
        Base.include_string(m, read(p, String), p)
        @test Base.invokelatest(m.f, 1, 2) == 3
    end

    #= 浮点字面量后接运算符：只告警不改 =#
    fl = Symbol("float-literal")
    withfile("s = 1.+2\nq = 2.-3\n") do p
        vs = checkfile(p; only = fl, quiet = true)
        @test length(vs) == 2
        @test all(v -> isnothing(v.fix), vs)
        checkfile(p; correct = true, quiet = true)
        @test read(p, String) == "s = 1.+2\nq = 2.-3\n"
        @test isempty(checkfile(p; only = sp, quiet = true))
    end

    #= 1.5.+x 的点是广播点，能自动补成 1.5 .+ x =#
    withfile("r = 1.5.+x\n") do p
        @test isempty(checkfile(p; only = fl, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == "r = 1.5 .+ x\n"
    end
end


@testset "行宽放宽到 120" begin
    sp = Symbol("line-width")

    #= 109 列：按旧的 100 会报，按新口径不报 =#
    body = "x = " * "a"^105 * "\n"
    withfile(body) do p
        @test textwidth(chomp(body)) > 100
        @test isempty(checkfile(p; only = sp, quiet = true))
    end

    #= 130 列仍要报 =#
    withfile("x = " * "a"^126 * "\n") do p
        @test length(checkfile(p; only = sp, quiet = true)) == 1
    end
end


@testset "报告按层级上色" begin
    withfile("x = a+b\n") do p
        log = tempname()
        withenv("CLICOLOR_FORCE" => "1", "NO_COLOR" => nothing) do
            open(log, "w") do io
                redirect_stdout(io) do
                    checkfile(p; quiet = false)
                end
            end
        end
        colored = read(log, String)
        @test occursin("\e[31m", colored)
        @test occursin("\e[0m", colored)

        log2 = tempname()
        withenv("CLICOLOR_FORCE" => nothing) do
            open(log2, "w") do io
                redirect_stdout(io) do
                    checkfile(p; quiet = false)
                end
            end
        end
        @test !occursin("\e[", read(log2, String))
    end
end


@testset "末尾汇总套框" begin
    io = IOBuffer()
    CodeStyle.sumbox(io, 11, 5, 6, 0)
    rows = split(String(take!(io)), "\n"; keepempty = false)
    @test length(rows) == 3
    @test startswith(rows[1], "┍━") && endswith(rows[1], "┑")
    @test startswith(rows[3], "┕━") && endswith(rows[3], "┙")
    @test occursin("合计 11 处：error 5 / warn 6 / info 0", rows[2])
    #= 框宽按显示宽度算，汉字占两列，三行必须等宽 =#
    @test allequal(textwidth.(rows))
    for (t, e, w, i) ∈ [(0, 0, 0, 0), (3, 1, 2, 0), (128, 100, 28, 0)]
        buf = IOBuffer()
        CodeStyle.sumbox(buf, t, e, w, i)
        @test allequal(textwidth.(split(String(take!(buf)), "\n"; keepempty = false)))
    end
end


@testset "运算符不是二元运算的七种情形" begin
    sp = Symbol("space-binary")

    #= ① -> 是匿名函数写法：两侧补空格，但 - 与 > 永远不拆 =#
    withfile("g = x->x+1\nh = (a, b)->a+b\n") do p
        @test length(checkfile(p; only = sp, quiet = true)) == 4
        checkfile(p; only = sp, correct = true, quiet = true)
        txt = read(p, String)
        @test txt == "g = x -> x + 1\nh = (a, b) -> a + b\n"
        @test !occursin("- >", txt)
        @test Meta.parseall(txt) isa Expr
    end

    #= ② 花括号里的类型参数不空 =#
    withfile("struct Dioid\n    x::Dioid{max,+,Int}\nend\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end
    withfile("t = Tuple{typeof(+),Int}\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end

    #= ③ 运算符当值用、后面直接收尾：右侧不空，但别跟等号粘在一起 =#
    withfile("function f(fn::Function = <)\n    return fn\nend\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end
    withfile("cnt = count(==('a'), \"sola\")\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end
    withfile("function f(fn::Function =<)\n    return fn\nend\n") do p
        @test !isempty(checkfile(p; only = sp, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test occursin("= <)", read(p, String))
    end

    #= ④ 运算符后面就换行：不往行尾塞空格 =#
    withfile("function c3(a::Int)\n    c = a +\n        a +\n        a\n    return c\nend\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
        @test isempty(checkfile(p; only = Symbol("trailing-space"), quiet = true))
    end
    withfile("function c4(a::Int)\n    c = a+\n        a\n    return c\nend\n") do p
        vs = checkfile(p; only = sp, quiet = true)
        @test length(vs) == 1
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == "function c4(a::Int)\n    c = a +\n        a\n    return c\nend\n"
    end

    #= ⑤ 字典的 => 连在一起不动 =#
    withfile("d = Dict(:a=>1, :b=>2)\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end

    #= ⑥ 运算符当函数名：左右都不空 =#
    names = join(["Base.:≠(a::XX, b::XX) where XX = a != b",
                  "Base.:*(a::T, b::T) where T = a * b",
                  "∪(a::T, b::T) where T = a ∪ b"], "\n") * "\n"
    withfile(names) do p
        @test isempty(checkfile(p; only = sp, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == names
    end
end


@testset "签名只在超 90 列时才拆" begin
    sg    = Symbol("signature-multiline")
    short = "function WFST(::N, ::N, ::I, ::O, ::W) where {N, I, O, W}\n    return nothing\nend\n"
    withfile(short) do p
        @test isempty(checkfile(p; only = sg, quiet = true))
    end
    #= 同样五个参数，把行拉长到 91 列才要求一行一个 =#
    long = "function WFST(::N, ::N, ::I, ::O, ::W, ::N, ::N, ::N, ::N, ::N, ::N, ::N, ::N, ::N, ::N) where {N}\n" *
           "    return nothing\nend\n"
    @test textwidth(first(split(long, "\n"))) > 90
    withfile(long) do p
        @test !isempty(checkfile(p; only = sg, quiet = true))
    end
end


@testset "函数名两个以上下划线且超 9 字符不提示" begin
    ns = Symbol("name-snake")
    withfile("function until_not_eps_states(T::Any, s::Int)\n    return s\nend\n") do p
        @test isempty(checkfile(p; only = ns, quiet = true))
    end
    withfile("function foo_bar()\n    return 1\nend\n") do p
        @test !isempty(checkfile(p; only = ns, quiet = true))
    end
    #= 下划线够多但名字短，仍然提示 =#
    withfile("function a_b_c()\n    return 1\nend\n") do p
        @test !isempty(checkfile(p; only = ns, quiet = true))
    end
end


@testset "不写 function 的定义前后空几行都行" begin
    bt   = Symbol("blank-toplevel")
    body = join(["const A = 1",
                 "f(x::Int) where Int = x",
                 "g(x::Int) where Int = x",
                 "# corner cases",
                 "h(x::Int) where Int = x",
                 "function big(x::Int)",
                 "    return x",
                 "end"], "\n") * "\n"
    withfile(body) do p
        @test isempty(checkfile(p; only = bt, quiet = true))
    end
end


@testset "module 体内也在查" begin
    body = "module M\n\nfunction foo_bar(x)\n    return x+y\nend\nend\n"
    withfile(body) do p
        ids = Set(v.rule for v ∈ checkfile(p; quiet = true))
        @test Symbol("name-snake") ∈ ids
        @test Symbol("arg-typed") ∈ ids
        @test Symbol("space-binary") ∈ ids
    end
end


@testset "乘方不查空格、复合赋值的等号不碰" begin
    sp = Symbol("space-binary")

    keep = join(["p = x^2", "q = x ^ 2", "r = a.^2", "s = a .^ 2"], "\n") * "\n"
    withfile(keep) do p
        @test isempty(checkfile(p; only = sp, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == keep
    end
    #= ⊻= ∘= 这种「符号 + 等号」是一体的，拆开就编不过 =#
    body = "function g(a::Int, b::Int)\n    a ⊻= b\n    a ∘= b\n    return a\nend\n"
    withfile(body) do p
        @test isempty(checkfile(p; only = sp, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == body
    end
    #= 普通赋值照样要补空格 =#
    withfile("xx=1\n") do p
        @test length(checkfile(p; only = sp, quiet = true)) == 1
    end
end


@testset "CRLF 文件不误报、改完还是 CRLF" begin
    crlf = join(["mutable struct Arc{D,I,O,W}",
                 "    next :: D  # state where this arc goes to",
                 "    i    :: I  # input label",
                 "    o    :: O  # output label",
                 "    w    :: W  # weight",
                 "end"], "\r\n") * "\r\n"
    withfile(crlf) do p
        write(p, crlf)
        @test isempty(checkfile(p; quiet = true))
        checkfile(p; correct = true, quiet = true)
        @test read(p, String) == crlf
    end
    #= 需要插空行的 CRLF 文件，插进去的也得是 \r\n =#
    gap = join(["struct A", "    x :: Int", "end",
                "function f(y::Int)", "    return y", "end"], "\r\n") * "\r\n"
    withfile(gap) do p
        write(p, gap)
        checkfile(p; correct = true, quiet = true)
        txt = read(p, String)
        @test count(==(Char(13)), txt) == count(==(Char(10)), txt)
        @test occursin("end\r\n\r\n\r\nfunction f", txt)
    end
end


@testset "本仓库自己合规范" begin
    root = dirname(@__DIR__)
    @test isempty(checkdir(joinpath(root, "src"); quiet = true))
end
