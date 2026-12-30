using Test
using CodeStyle

# ── 夹具：每个用例一段最小样本，写进临时文件再查 ──────────────────────────

const CASES = [
    #  规则 id                     样本
    ("operator-ascii",  "x = a != b\n"),
    ("space-binary",    "y = a+b\n"),
    ("space-keyword",   "if(a)\n    return 1\nend\n"),
    ("typeanno-space",  "z :: Int = 1\n"),
    ("indent-tab",      "if a\n\treturn 1\nend\n"),
    ("trailing-space",  "x = 1   \n"),
    ("blank-max",       "a = 1\n\n\n\n\nb = 2\n"),
    ("eof-newline",     "x = 1"),
    ("docstring-period", "\"\"\"\n    g()\n\n摘要句。\n\"\"\"\nfunction g()\n    return 1\nend\n"),
    ("docstring-indent", "\"\"\"\n  g()\n\n摘要\n\"\"\"\nfunction g()\n    return 1\nend\n"),
    ("docstring-attach", "\"\"\"\n    g()\n\n摘要\n\"\"\"\n\nfunction g()\n    return 1\nend\n"),
    ("name-snake",      "function foo_bar()\n    return 1\nend\n"),
    ("arg-typed",       "function h(x)\n    return x\nend\n"),
    ("line-width",      "x = " * join(1:40, " + ") * "\n"),
    ("struct-align",    "struct P\n    a :: Int\n    bb :: Int\nend\n"),
    ("assign-align",    "a = 1\nbbb = 2\n"),
    ("todo-priority",   "# TODO: 这里要改\nx = 1\n"),
    ("unicode-stack",   "ϵ̂₁ = 1\n"),
    ("nothing-compare", "y = cfg.target === nothing\n"),
    ("kwarg-shorthand", "f(x; a = a)\n"),
]

#= 把样本写进临时文件，交给 body 检查（do 块把函数放在第一个参数） =#
function withfile(body::Function, text::String)
    dir = mktempdir()
    p   = joinpath(dir, "sample.jl")
    write(p, text)
    return body(p)
end


#= 抓一次调用的终端输出 =#
function grab(f::Function)
    log = tempname()
    open(log, "w") do io
        redirect_stdout(f, io)
    end
    return read(log, String)
end


#= 把文件当模块跑一遍，取出里面某个函数（改名后语义不变靠它验） =#
function loadf(p::AbstractString, name::Symbol)
    m = Module()
    Base.include_string(m, read(p, String), p)
    return Base.invokelatest(getfield, m, name)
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


@testset "结构体对齐只认成列，不认留几格" begin
    #= 整块往右推、但每行推得一样多，照样是成列的，不许报也不许改回最短留白 =#
    sp   = Symbol("struct-align")
    wide = "struct Note\n    midi  :: Int16          # 音高，MIDI 号\n" *
           "    onset :: Float32        # 起点（拍）\n    vel   :: Float32        # 力度\nend\n"
    withfile(wide) do p
        @test isempty(checkfile(p; only = sp, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test read(p, String) == wide
    end
    #= 只有一行带注释时，注释列没得比，也不报 =#
    withfile("struct S\n    a  :: Int\n    bb :: Float32   # 说明\nend\n") do p
        @test isempty(checkfile(p; only = sp, quiet = true))
    end
    #= 两列里任一列真不齐了才报，改完必须收敛 =#
    withfile("struct S\n    midi :: Int16    # 一\n    onset :: Float32 # 二\nend\n") do p
        @test !isempty(checkfile(p; only = sp, quiet = true))
        checkfile(p; only = sp, correct = true, quiet = true)
        @test isempty(checkfile(p; only = sp, quiet = true))
    end
end


@testset "解析不了的文件整份不改，只报位置" begin
    #= 缺一个 end 时整份文件都不动：改一半会让用户回去看时前后风格不一致，
    #  只把第一处报错行报出来，语法交给他自己修 =#
    body = "module M\nfunction f1(a)\n    return a+1\nend\n\nfunction f2(a)\n    b = a+1\n" *
           "    return b\n\nfunction f3(a)\n    return a*2\nend\nend\n"
    withfile(body) do p
        vs = checkfile(p; quiet = true)
        @test length(vs) == 1
        @test vs[1].rule === Symbol("syntax-error")
        @test isnothing(vs[1].fix)
        @test 1 < vs[1].line ≤ count('\n', body)
        @test occursin("整份文件不改", vs[1].msg)
        checkfile(p; correct = true, quiet = true)
        @test read(p, String) == body                 #= 一个字节都没动 =#
        checkfunction(p, "f1"; correct = true, quiet = true)
        @test read(p, String) == body                 #= 按函数改也整份拒绝 =#
    end
    #= 能解析的文件照旧改，不因为这条规则缩手 =#
    withfile("y = a+b\n") do p
        checkfile(p; correct = true, quiet = true)
        @test read(p, String) == "y = a + b\n"
    end
end


@testset "调用加空格：只在坏文件上出现，整份拒绝" begin
    #= `f (a)`、`E [q]` 这种空格在 Julia 里本身就是语法错误（只有宏参数位置能过，
       而那一带 rnspacecall 故意不碰），所以规则只能直接喂视角验证；
       走文件入口时它撞上语法检查，报 syntax-error、一处不动 =#
    text = "f (a)\n"
    vs   = ruleof(Symbol("space-call")).run(CodeStyle.parsesrc("t.jl", text))
    @test length(vs) == 1
    @test vs[1].fix == ""
    @test vs[1].span == 2:2
    withfile(text) do p
        got = checkfile(p; quiet = true)
        @test length(got) == 1 && got[1].rule === Symbol("syntax-error")
    end
    #= `x isa (T)` 是中缀用法，不是「调用前多了空格」：真改了就成三参数的意思 =#
    withfile("y = x isa (Tuple{Symbol, Int} where Int)\n") do p
        @test isempty(checkfile(p; only = Symbol("space-call"), quiet = true))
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
    v1 = [v for v ∈ checkdoc(p1; quiet = true) if v.rule === Symbol("md-double-backslash")]
    @test length(v1) == 1
    @test v1[1].line == 2

    #= 正文里单提一个 $ 字符、下一行也没公式，不当跨行 =#
    p2 = joinpath(dir, "b.md")
    write(p2, "公式 \$ 不带空格这条只看成对出现\n下一行没有公式\n")
    @test isempty([v for v ∈ checkdoc(p2; quiet = true) if v.rule === Symbol("md-dollar-space")])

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
    @test read(p, String) == "共 3 个元素，第 2 行是 `sometext` 结尾。用 `f(x)` 调用，共 2 次。\n"

    #= 反引号里是代码，里面的数字不要求空格 =#
    p2 = joinpath(dir, "f.md")
    write(p2, "看 `x1` 这一行\n")
    @test isempty(checkdoc(p2; quiet = true))
end


@testset "markdown 一段一行" begin
    dir = mktempdir()
    pl  = Symbol("md-paragraph-line")

    #= 空行隔开的一段就是一行：中文并起来紧贴，不加空格 =#
    p = joinpath(dir, "a.md")
    write(p, "第一句，\n第二句：\n第三句。\n")
    @test count(v -> v.rule === pl, checkdoc(p; quiet = true)) == 2
    checkdoc(p; correct = true, quiet = true)
    @test read(p, String) == "第一句，第二句：第三句。\n"
    @test isempty(checkdoc(p; quiet = true))

    #= 纯西文之间补一格，两侧有一侧是汉字/全角标点就紧贴 =#
    p2 = joinpath(dir, "b.md")
    write(p2, "foo,\nbar baz.\n")
    checkdoc(p2; correct = true, quiet = true)
    @test read(p2, String) == "foo, bar baz.\n"
    p3 = joinpath(dir, "b2.md")
    write(p3, "比字节：\n`correct = true` 之后才算过。\n")
    checkdoc(p3; correct = true, quiet = true)
    @test read(p3, String) == "比字节：`correct = true` 之后才算过。\n"

    #= 列表项各占一行，但列表前后的正文照并；表格、围栏、引用、标题、缩进代码、
       链接定义、硬换行都整行不碰 =#
    keep = ["`audit-real.jl` 对那 M 个文件也会真跑一遍：", "`correct = true` 之后字节没变才算过。",
            "+ 1. 第一条可以单独成行, 因为它是子片段", "+ 2. 第二条也可以单独成行", "",
            "| a | b |", "| --- | --- |", "",
            "```", "a,", "b", "```", "",
            "> 引用一，", "> 引用二。", "",
            "## 标题", "",
            "缩进代码：", "    code line", "",
            "见 [文档][ref]，", "[ref]: https://example.com", "",
            "硬换行  ", "下一行。"]
    p4 = joinpath(dir, "c.md")
    write(p4, join(keep, "\n") * "\n")
    checkdoc(p4; correct = true, quiet = true)
    want = ["`audit-real.jl` 对那 M 个文件也会真跑一遍：`correct = true` 之后字节没变才算过。",
            "+ 1. 第一条可以单独成行, 因为它是子片段", "+ 2. 第二条也可以单独成行", "",
            "| a | b |", "| --- | --- |", "",
            "```", "a,", "b", "```", "",
            "> 引用一，", "> 引用二。", "",
            "## 标题", "",
            "缩进代码：", "    code line", "",
            "见 [文档][ref]，", "[ref]: https://example.com", "",
            "硬换行  ", "下一行。"]
    @test read(p4, String) == join(want, "\n") * "\n"

    #= 列表项自己的续行归 md-list-line 管，段落规则不去碰 =#
    p5 = joinpath(dir, "d.md")
    write(p5, "- 第一条，\n  续行一。\n- 第二条，\n  续行二。\n")
    vs = checkdoc(p5; quiet = true)
    @test count(v -> v.rule === Symbol("md-list-line"), vs) == 2
    @test isempty([v for v ∈ vs if v.rule === pl])
    checkdoc(p5; correct = true, quiet = true)
    @test read(p5, String) == "- 第一条，续行一。\n- 第二条，续行二。\n"

    #= CRLF 文件并完还是 CRLF =#
    p6 = joinpath(dir, "e.md")
    write(p6, "第一句，\r\n第二句。\r\n")
    checkdoc(p6; correct = true, quiet = true)
    @test read(p6, String) == "第一句，第二句。\r\n"
end


@testset "markdown 列表正文占一行" begin
    dir = mktempdir()
    ll  = Symbol("md-list-line")

    #= 中文续行并回条目，标点紧贴；西文续行补一格 =#
    p = joinpath(dir, "a.md")
    write(p, "- 第一条说明，这里很长\n  续行一，还没完\n  续行二。\n- 第二条。\n")
    @test count(v -> v.rule === ll, checkdoc(p; quiet = true)) == 2
    checkdoc(p; correct = true, quiet = true)
    @test read(p, String) == "- 第一条说明，这里很长续行一，还没完续行二。\n- 第二条。\n"
    @test isempty(checkdoc(p; quiet = true))

    p2 = joinpath(dir, "b.md")
    write(p2, "1. first point is long\n   and continues here.\n")
    checkdoc(p2; correct = true, quiet = true)
    @test read(p2, String) == "1. first point is long and continues here.\n"

    #= 汉字紧挨行内代码要多补一格，否则并完 md-space-code 还得再改一轮 =#
    p3 = joinpath(dir, "c.md")
    write(p3, "- 这里用 `f(x)`\n  算一遍。\n")
    checkdoc(p3; correct = true, quiet = true)
    @test read(p3, String) == "- 这里用 `f(x)` 算一遍。\n"
    @test isempty(checkdoc(p3; quiet = true))

    #= 条目里有图片、`$$` 公式、围栏的整条不动；嵌套列表的正文也并；硬换行不并 =#
    keep = ["- 看图", "  ![图](a.png)", "  说明文字。", "",
            "- 公式", "  \$\$", "  E = mc^2", "  \$\$", "",
            "- 示例", "  ```julia", "  x = 1", "  ```", "",
            "- 外层", "  接着写。", "  - 内层", "    内层续行。", "",
            "- 硬换行  ", "  下一行。"]
    p4 = joinpath(dir, "d.md")
    write(p4, join(keep, "\n") * "\n")
    checkdoc(p4; correct = true, quiet = true)
    want = ["- 看图", "  ![图](a.png)", "  说明文字。", "",
            "- 公式", "  \$\$", "  E = mc^2", "  \$\$", "",
            "- 示例", "", "  ```julia", "  x = 1", "  ```", "",
            "- 外层接着写。", "  - 内层内层续行。", "",
            "- 硬换行  ", "  下一行。"]
    @test read(p4, String) == join(want, "\n") * "\n"

    #= 不缩进的懒惰续行也并回条目（CommonMark 里那本来就是条目正文的一部分）；
       空行开的新段落不算，标题/表格把列表断开 =#
    p5 = joinpath(dir, "e.md")
    write(p5, "8. 只把那个函数取出来单独跑规则。\n切片的坑在于「片可能是半截的」。\n")
    checkdoc(p5; correct = true, quiet = true)
    @test read(p5, String) == "8. 只把那个函数取出来单独跑规则。切片的坑在于「片可能是半截的」。\n"

    p6 = joinpath(dir, "f.md")
    write(p6, "- 条目\n\n新段落第一行\n新段落第二行\n\n- 条目\n## 标题\n正文\n")
    checkdoc(p6; correct = true, quiet = true)
    @test read(p6, String) == "- 条目\n\n新段落第一行新段落第二行\n\n- 条目\n\n## 标题\n\n正文\n"

    #= 法律文本要逐字保留，LICENSE / COPYING / NOTICE 整份放过 =#
    for name ∈ ("LICENSE.md", "LICENSE-MIT.md", "COPYING", "NOTICE.md")
        p7 = joinpath(dir, name)
        write(p7, "1. Text wraps here\nand goes on for a while.\n")
        @test isempty(checkdoc(p7; quiet = true))
        checkdoc(p7; correct = true, quiet = true)
        @test read(p7, String) == "1. Text wraps here\nand goes on for a while.\n"
    end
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
        @test any(v -> v.rule === Symbol("banner-format"), checkfile(p; quiet = true))

        #= 内容超出框宽 =#
        write(p, join([short, "#   标题", mid, "#  " * "字"^26, bot,
                       "", "", "x = 1"], "\n") * "\n")
        @test any(v -> v.rule === Symbol("banner-width"), checkfile(p; quiet = true))

        #= 框宽超过 82 列 =#
        widetop = "# ┍" * "━"^100 * "┑"
        write(p, join([widetop, "#   标题", "# ┝" * "━"^100 * "┥",
                       "# ┕" * "━"^100 * "┙", "", "", "x = 1"], "\n") * "\n")
        @test any(v -> v.rule === Symbol("banner-width"), checkfile(p; quiet = true))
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

    #= `== (…)` 是当值用：补空格会把它变成比较运算，规则故意不碰。
       这种写法本身也编不过（Julia 报 whitespace is not allowed），
       走文件入口整份拒绝、一个字节不动 =#
    bad = "count( == ('a'), \"sola\")\n"
    @test isempty(ruleof(sp).run(CodeStyle.parsesrc("t.jl", bad)))
    withfile(bad) do p
        got = checkfile(p; correct = true, quiet = true)
        @test length(got) == 1 && got[1].rule === Symbol("syntax-error")
        @test read(p, String) == bad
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

    #= 浮点字面量后接运算符：只告警不改。`1.+2` 本身也是语法错误，
       所以走文件入口整份拒绝、一个字节不动；规则层面按视角直接验证 =#
    fl  = Symbol("float-literal")
    bad = "s = 1.+2\nq = 2.-3\n"
    vs  = ruleof(fl).run(CodeStyle.parsesrc("t.jl", bad))
    @test length(vs) == 2
    @test all(v -> isnothing(v.fix), vs)
    withfile(bad) do p
        got = checkfile(p; correct = true, quiet = true)
        @test length(got) == 1 && got[1].rule === Symbol("syntax-error")
        @test read(p, String) == bad
    end
    @test isempty(ruleof(sp).run(CodeStyle.parsesrc("t.jl", bad)))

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


@testset "关键字参数简写：只认分号之后" begin
    id   = Symbol("kwarg-shorthand")
    hits = t -> withfile(t) do p
        checkfile(p; only = id, quiet = true)
    end

    #= 分号之后的 `name = name` 才缩 =#
    @test length(hits("f(x; a = a, b = b)\n")) == 2
    @test length(hits("f(x;\n  a = a,\n  b = b)\n")) == 2
    #= 多层括号各管各的分号 =#
    @test length(hits("g(f(x; a = a); b = b)\n")) == 2
    #= 已经是简写的、名字不同的、右边不是裸标识符的，都不报 =#
    @test isempty(hits("f(x; a)\n"))
    @test isempty(hits("f(x; a = b)\n"))
    @test isempty(hits("f(x; a = a + 1)\n"))
    @test isempty(hits("f(x; a = a...)\n"))
    #= 没有分号就是位置参数，缩了就变语义 =#
    @test isempty(hits("f(x, a = a)\n"))
    #= 定义处的 `= a` 是默认值，缩了会变必填 =#
    @test isempty(hits("f(x; a = a) = x\n"))
    @test isempty(hits("function f(; a = a)\n    return a\nend\n"))
    #= 定义签名里的默认值再套一层调用，里层照改 =#
    @test length(hits("function f(x = g(; a = a))\n    return x\nend\n")) == 1

    #= 缩完还是同一个调用 =#
    body = """
    target(x; a = 0, b = 0) = x + 10 * a + b

    function calc()
        a = 3
        b = 4
        return target(1; a = a, b = b)
    end
    """
    withfile(body) do p
        @test Base.invokelatest(loadf(p, :calc)) == 35
        checkfile(p; only = id, correct = true, quiet = true)
        txt = read(p, String)
        @test occursin("target(1; a, b)", txt)
        @test Base.invokelatest(loadf(p, :calc)) == 35
    end
end


@testset "只打印某一层" begin
    #= 这段同时带一个 error（二元运算符空格）和一个 warn（形参带类型） =#
    body = "function h(x)\n    return x+1\nend\n"
    withfile(body) do p
        all3 = grab(() -> checkfile(p))
        err  = grab(() -> checkfile(p; sev = :error))
        wrn  = grab(() -> checkfile(p; sev = :warn))
        inf  = grab(() -> checkfile(p; sev = :info))

        @test occursin("二元运算符空格", all3) && occursin("形参带类型", all3)
        @test occursin("二元运算符空格", err)
        @test !occursin("形参带类型", err)
        @test occursin("只看 error，共 1 处", err)
        @test occursin("形参带类型", wrn)
        @test !occursin("二元运算符空格", wrn)
        @test occursin("这一层没有", inf)
        #= 合计永远按全部算，不看只看哪一层 =#
        @test occursin("合计 2 处：error 1 / warn 1", err)
        @test_throws ArgumentError checkfile(p; sev = :nope)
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
    #= 反过来：短签名被拆成多行，要并回一行 =#
    split_short = "function gap(a::Int,\n             b::Int)\n    return a + b\nend\n"
    withfile(split_short) do p
        hits = checkfile(p; only = sg, quiet = true)
        @test length(hits) == 1
        checkfile(p; only = sg, correct = true, quiet = true)
        @test read(p, String) == "function gap(a::Int, b::Int)\n    return a + b\nend\n"
    end
end


@testset "调用能一行就一行" begin
    cl = Symbol("call-oneline")
    #= 拆开写的调用放得下就并回去 =#
    broken = "run() = f(x; correct, only,\n           quiet)\n"
    withfile(broken) do p
        hits = checkfile(p; only = cl, quiet = true)
        @test length(hits) == 1
        checkfile(p; only = cl, correct = true, quiet = true)
        @test read(p, String) == "run() = f(x; correct, only, quiet)\n"
    end
    #= 已经是一行、或并完超过 90 列的，不报 =#
    withfile("run() = f(x; correct, only, quiet)\n") do p
        @test isempty(checkfile(p; only = cl, quiet = true))
    end
    wide = "run() = f(" * join(("argument" * string(k) for k ∈ 1:8), ", ") * ",\n           tail)\n"
    withfile(wide) do p
        @test isempty(checkfile(p; only = cl, quiet = true))
    end
    #= 注释里、运算符后面的换行不并（并了会改语义或吃掉注释） =#
    withfile("run() = f(a,  # 说明\n           b)\n") do p
        vs = checkfile(p; only = cl, quiet = true)
        @test isempty(vs)
    end
    withfile("run() = f(a &&\n           b)\n") do p
        @test isempty(checkfile(p; only = cl, quiet = true))
    end
    #= if / while 后面那对括号不是调用 =#
    withfile("run(a) = if (\n    a,\n)\n    a\nend\n") do p
        @test isempty(checkfile(p; only = cl, quiet = true))
    end
    #= 定义签名归 signature-multiline 管，这里不重复报 =#
    withfile("function gap(a::Int,\n             b::Int)\n    return a\nend\n") do p
        @test isempty(checkfile(p; only = cl, quiet = true))
        @test length(checkfile(p; only = Symbol("signature-multiline"), quiet = true)) == 1
    end
    #= 并完还能跑 =#
    body = """
    add(a, b) = a + b

    function calc()
        return add(1,
                   2)
    end
    """
    withfile(body) do p
        @test Base.invokelatest(loadf(p, :calc)) == 3
        checkfile(p; correct = true, quiet = true)
        txt = read(p, String)
        @test occursin("return add(1, 2)", txt)
        @test Base.invokelatest(loadf(p, :calc)) == 3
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
    #= ⊻= ÷= 这种「符号 + 等号」是一体的，拆开就编不过（∘= 这类 Julia 自己都不收，
       本就不该出现在能解析的文件里） =#
    body = "function g(a::Int, b::Int)\n    a ⊻= b\n    a ÷= b\n    return a\nend\n"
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


@testset "每个函数都有自己的 docstring" begin
    miss = String[]
    for f ∈ CodeStyle.walkpaths("src", ".jl")
        src = CodeStyle.readsrc(f)
        for it ∈ CodeStyle.finddefs(src)
            it.start == it.anchor || continue
            push!(miss, string(basename(f), ":", it.anchor, " ", it.name))
        end
    end
    @test isempty(miss)
    #= docstring 与定义之间不留空行，改完仍然紧贴 =#
    gap = "\"\"\"\n    g()\n\n摘要\n\"\"\"\n\n\nfunction g()\n    return 1\nend\n"
    withfile(gap) do p
        checkfile(p; only = Symbol("docstring-attach"), correct = true, quiet = true)
        @test read(p, String) == "\"\"\"\n    g()\n\n摘要\n\"\"\"\nfunction g()\n    return 1\nend\n"
    end
    #= 赋值块串的收尾行不能被当成 docstring 开头：那样会一路配到文件末尾 =#
    block = "s = \"\"\"\n    正文\n    \"\"\"\n\n\nfunction k(x)\n    return x\nend\n"
    withfile(block) do p
        @test isempty(checkfile(p; only = Symbol("docstring-attach"), quiet = true))
        @test isempty(checkfile(p; only = Symbol("docstring-indent"), quiet = true))
        @test isempty(checkfile(p; only = Symbol("docstring-period"), quiet = true))
    end
end


@testset "本仓库自己合规范" begin
    root = dirname(@__DIR__)
    @test isempty(checkdir(joinpath(root, "src"); quiet = true))
    #= examples/ 下的审计脚本是给人看的示范，也得过自己这关 =#
    @test isempty(checkdir(joinpath(root, "examples"); quiet = true))
end


# ── 改别人仓库时「不许误杀」的回归网 ──────────────────────────────────────
#= 自动修正只许动空白与排版：下面每一条都是审计里真把代码改坏过的写法，
#  要求「改完语法树不变」「改完不再报可修」「再改一遍一个字节不动」 =#

#= 有意改变语义表示的规则：值等价，但不是同一棵树，比较时跳过 =#
const SEMANTIC = Symbol[Symbol("operator-ascii"), Symbol("nothing-compare"),
                        Symbol("kwarg-shorthand"), Symbol("docstring-indent"),
                        Symbol("docstring-period"), Symbol("docstring-attach")]

#= 比两棵树，剔掉 LineNumberNode——改空白当然会动行号 =#
sameast(a::Any, b::Any) = isequal(a, b)

function sameast(a::Expr, b::Expr)
    a.head === b.head || return false
    la = Any[x for x ∈ a.args if !(x isa LineNumberNode)]
    lb = Any[x for x ∈ b.args if !(x isa LineNumberNode)]
    length(la) == length(lb) || return false
    return all(sameast(x, y) for (x, y) ∈ zip(la, lb))
end

sameast(a::Expr, b::Any) = false
sameast(a::Any, b::Expr) = false


#= 审计抓到的、曾经会改坏别人代码的写法，逐条留样 =#
const SAFE = [
    #  说明                                  样本
    ("有理数字面量",      "x = 1//2\n"),
    ("矩阵分列",          "m = [16.0+0.0im  -4.0+4.0im]\n"),
    ("广播点与限定访问",  "v = a.*b'\nimport Base.*\n"),
    ("前缀字符串字面量",  "t = MIME\"text/plain\"()\nr = r\"\\d+\"\n"),
    ("插值后的元组",      "s = \"\$dimension (1.0, 1)\"\n"),
    ("宏参数",            "@recipe IntervalPlot (interval,) begin\n    1\nend\n"),
    ("运算符当函数名",    "@inline +(a::Int) = a\nmacro >(exs...)\n    esc(exs[1])\nend\n"),
    ("值位置的运算符",    "f = all(col -> ==(length(x))(length(y)), cols)\n"),
    ("引用符号",          "q = :(*)\nw = :≤\nu = Base.:+\n"),
    ("自定义长算子",      "markershape --> :auto\n"),
    ("十六进制浮点",      "h = 0x1.d2a51dbd7194fp-6\n"),
    ("宏后的一元负号",    "@assert -0.5 <= a\n"),
    ("关键字 in",         "for x in y\n    println(x)\nend\n"),
    ("in 当方法名",       "in(key, v::Base.KeySet) = key ∈ v\n"),
    ("块注释与字符串",    "#= a+b 与 x->y =#\ns = \"a+b  #= 不是注释 =#\"\nc = `echo a+b`\n"),
    ("单行 docstring",    "\"doc\"\nfunction f()\n    return 1\nend\n"),
    ("字符字面量的引号",  "c = '\"'\nd = 'x'\n"),
    ("对齐已就位",        join(["mutable struct Arc{D,I,O,W}",
                                "    next :: D  # 去哪",
                                "    i    :: I  # 输入",
                                "    w    :: W  # 权重",
                                "end"], "\n") * "\n"),
    #= 块串的收尾三引号长在行首，别把它当成新 docstring 的起点 =#
    ("块串收尾三引号",    "const DOC = raw\"\"\"\n正文\n\"\"\"\n\nfunction f()\n    return 1\nend\n"),
    #= 掩码把字符串换成空格后，`var\"…\"` 后面那个 :: 看着像多打了空格 =#
    ("转义符号后的类型注解", "@cenum var\"##Ctag#1\"::UInt32 begin\n    A = 0\nend\n"),
]

@testset "改完语法树不变" begin
    for (what, text) ∈ SAFE
        withfile(text) do p
            ex  = Meta.parseall(text)
            checkfile(p; correct = true, skip = SEMANTIC, quiet = true)
            got = read(p, String)
            @test sameast(ex, Meta.parseall(got))
            #= 改完还得收敛：不许留「报了却改不动」的残留 =#
            left = [v for v ∈ checkfile(p; skip = SEMANTIC, quiet = true) if !isnothing(v.fix)]
            @test isempty(left)
            #= 幂等：再改一遍一个字节都不许动 =#
            checkfile(p; correct = true, skip = SEMANTIC, quiet = true)
            @test read(p, String) == got
        end
    end
    #= 引用符号 `: *` 这种写法一解析就带 ParseError 对象，树没法比，只比「一个字节没动」 =#
    withfile("s = : *\nt = : ?\n") do p
        checkfile(p; correct = true, skip = SEMANTIC, quiet = true)
        @test read(p, String) == "s = : *\nt = : ?\n"
    end
end


@testset "文件形态的边角" begin
    #= 空文件保持空；只有空行的文件不炸 =#
    withfile("") do p
        checkfile(p; correct = true, quiet = true)
        @test read(p, String) == ""
    end
    withfile("\n\n\n") do p
        checkfile(p; correct = true, quiet = true)
        @test isfile(p)
    end
    #= BOM 保留，且只留一个 =#
    withfile("\ufeffmodule B\na=1+2\nend\n") do p
        checkfile(p; correct = true, quiet = true)
        txt = read(p, String)
        @test startswith(txt, "\ufeff")
        @test count(==('\ufeff'), txt) == 1
    end
    #= 非法 UTF-8 不许把一次目录扫描炸掉 =#
    dir = mktempdir()
    bad = joinpath(dir, "bad.jl")
    write(bad, UInt8[0x6d, 0x20, 0x3d, 0x20, 0xff, 0xfe, 0x0a])
    @test checkfile(bad; correct = true, quiet = true) isa Vector
end


@testset "md 文件走 md 规则" begin
    #= 直接对 .md 调 checkfile 时不能套代码规则，否则 URL 里的 - 与 = 会被拆开 =#
    md  = "[![][docs-stable-img]][docs-stable-url]\n"
    dir = mktempdir()
    p   = joinpath(dir, "README.md")
    write(p, md)
    checkfile(p; correct = true, quiet = true)
    @test read(p, String) == md
end


@testset "只改点名的那一个函数" begin
    body = "module S\na=1+2\nfunction only(x::Int)\n    y=x*2\n    z= y+1\n    return z\nend\nb=3+4\nend\n"
    withfile(body) do p
        ex = Meta.parseall(body)
        checkfunction(p, "only"; correct = true, quiet = true)
        txt = read(p, String)
        @test sameast(ex, Meta.parseall(txt))
        @test occursin("    y = x * 2\n    z = y + 1\n", txt)   #= 函数里都改到 =#
        @test occursin("a=1+2", txt) && occursin("b=3+4", txt)  #= 函数外一个字节不动 =#
    end
end


@testset "护栏拦得住坏规则" begin
    #= 拿一条故意改坏的规则喂 scanfile：语法树一变就得撤回，一个字都不许落盘 =#
    text = "module G\nx = a + b\nend\n"
    #= 假规则：把第一个加号改成减号，改完再扫就没有加号了 =#
    fake(id::Symbol) = CodeStyle.Rule(id, "假规则", "test", :error, true,
                                      src -> begin
                                          ci = findfirst(==('+'), src.chars)
                                          isnothing(ci) && return Violation[]
                                          return [CodeStyle.viol(src, id, ci, "把加号改成减号";
                                                                 fix = "-", span = ci:ci)]
                                      end)
    got, out, n = CodeStyle.scanfile("t.jl", text, [fake(Symbol("fake-bad"))], nothing, true)
    @test got == text && n == 0                                  #= 撤回后一个字节没动 =#
    @test any(v -> v.rule === Symbol("autofix-guard"), out)      #= 报出来了 =#
    #= 语义白名单里的规则不受这条限制，改完允许语法树不同 =#
    got2, out2, n2 = CodeStyle.scanfile("t.jl", text, [fake(Symbol("kwarg-shorthand"))], nothing, true)
    @test got2 == "module G\nx = a - b\nend\n" && n2 == 1
    @test !any(v -> v.rule === Symbol("autofix-guard"), out2)
end


@testset "一批里混进一条坏改动：坏的拒改，其余照改" begin
    #= 整批一起撤会把同一条规则在这个文件里的正经活全废掉，
    #  外面就看见「改完还报」；所以要退回逐条试，只扔坏的那条 =#
    text = "module G\nx = a+b\ny = a+b\nend\n"
    fake(id::Symbol) = CodeStyle.Rule(id, "假规则", "test", :error, true,
                                      src -> begin
                                          out = Violation[]
                                          for i ∈ 1:length(src.lines)
                                              r = src.lines[i]
                                              t = String(src.chars[r])
                                              k = findfirst(==('+'), t)
                                              isnothing(k) && continue
                                              if occursin("y", t[1:(k - 1)])
                                                  #= 坏改动：把这一行的定义名换掉，语义就变了 =#
                                                  cj = r.start + findfirst(==('y'), t) - 1
                                                  push!(out, CodeStyle.viol(src, id, cj, "改名字";
                                                                            fix = "z",
                                                                            span = cj:cj))
                                              elseif k > 1 && t[k - 1] ≠ ' '
                                                  #= 正经活：加号两侧补空格，补完就不会再报 =#
                                                  ci = r.start + k - 1
                                                  push!(out, CodeStyle.viol(src, id, ci, "补空格";
                                                                            fix = " + ",
                                                                            span = ci:ci))
                                              end
                                          end
                                          return out
                                      end)
    got, out, n = CodeStyle.scanfile("t.jl", text, [fake(Symbol("fake-mix"))], nothing, true)
    @test got == "module G\nx = a + b\ny = a+b\nend\n"          #= 安全的改了，危险的原样 =#
    @test n == 1
    @test count(v -> v.rule === Symbol("autofix-guard"), out) == 1
    @test sameast(Meta.parseall(text), Meta.parseall(got))
end


@testset "函数片扩到能解析为止" begin
    #= `codeflavor = if …` 这种行内开块让 blockend 少算一层，
    #  切出来的函数片会缺最后那个 end；扩片之后才谈得上比语法树 =#
    body = join(["module M",
                 "x=1",
                 "function f(a::Int)",
                 "    codeflavor = if a > 1",
                 "        a",
                 "    else",
                 "        a+1",
                 "    end",
                 "    y = codeflavor+1",
                 "    return y",
                 "end",
                 "z=2+3",
                 "end",
                 ""], "\n")
    withfile(body) do p
        ex = Meta.parseall(body)
        @test isnothing(CodeStyle.astof(join(split(body, '\n')[3:8], "\n")))  #= 原始片的确是半截 =#
        checkfunction(p, "f"; correct = true, quiet = true)
        txt = read(p, String)
        @test sameast(ex, Meta.parseall(txt))                    #= 整文件语法树不变 =#
        @test occursin("    y = codeflavor + 1\n", txt)          #= 函数里改到了 =#
        @test occursin("z=2+3\n", txt)                           #= 函数外没动 =#
    end
end
