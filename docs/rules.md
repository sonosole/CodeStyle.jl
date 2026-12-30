# 规则与出处对照表

`docs/code-style.md` 定 Julia 代码规范，`docs/md-style.md` 定 markdown / LaTeX 规范。本库把两份文档拆成可机检的条目，每条规则的「出处」直接指向对应小节——报告里文件名后面括号里的 `docs/xxx.md § 小节` 就是这张表里的那一列。

严重级：`error` 挡路、`warn` 该改、`info` 提醒。「可自动修」为「是」的规则在 `correct = true` 时会直接改写文件；为「否」的只报不改（改法得人来定，比如起名）。只想看某一层时给入口传 `sev = :error` / `:warn` / `:info`（缺省 `:all` 全印）。

## 代码规则（35 条）

| 规则 id | 中文名 | 严重级 | 可自动修 | 出处 |
| --- | --- | --- | --- | --- |
| `indent-tab` | 缩进不用制表符 | error | 是 | docs/code-style.md § 对齐 |
| `blank-max` | 连续空行上限 | error | 是 | docs/code-style.md § 空行 |
| `docstring-attach` | docstring 紧贴定义 | error | 是 | docs/code-style.md § 空行 |
| `blank-toplevel` | 顶层空行 | error | 是 | docs/code-style.md § 空行 |
| `operator-ascii` | 数学符号进代码 | error | 是 | docs/code-style.md § 数学符号直接进代码 |
| `space-binary` | 二元运算符空格 | error | 是 | docs/code-style.md § 空格 |
| `macro-dot-space` | 宏名 `@.` 后空一格 | error | 是 | docs/code-style.md § 运算符的边界情况 |
| `float-literal` | 浮点字面量歧义 | warn | 否 | docs/code-style.md § 运算符的边界情况 |
| `nothing-compare` | 判空用 isnothing | warn | 是 | docs/code-style.md § 与 nothing 比较 |
| `space-call` | 调用不加空格 | error | 是 | docs/code-style.md § 空格 |
| `space-keyword` | 关键字后空格 | error | 是 | docs/code-style.md § 空格 |
| `typeanno-space` | 类型注解空格 | error | 是 | docs/code-style.md § 对齐 |
| `kwarg-shorthand` | 关键字参数简写 | error | 是 | docs/code-style.md § 关键字参数简写 |
| `struct-align` | 结构体字段对齐 | error | 是 | docs/code-style.md § 对齐 |
| `assign-align` | 赋值对齐 | warn | 是 | docs/code-style.md § 对齐 |
| `comment-align` | 行尾注释对齐 | warn | 是 | docs/code-style.md § 对齐 |
| `signature-multiline` | 签名一行一参 | error | 是 | docs/code-style.md § 函数参数很多的 |
| `call-oneline` | 调用不必拆行 | warn | 是 | docs/code-style.md § 调用能一行就一行 |
| `arg-typed` | 形参带类型 | warn | 否 | docs/code-style.md § 函数输入尽量有类型 |
| `banner-format` | 横幅等宽 | error | 否 | docs/code-style.md § 文件开头释义 |
| `banner-width` | 横幅不超宽 | error | 否 | docs/code-style.md § 文件开头释义 |
| `fileheader-gap` | 文件头留白 | error | 是 | docs/code-style.md § 文件开头释义 |
| `docstring-indent` | docstring 签名缩进 | error | 是 | docs/code-style.md § Docstring 规范 |
| `docstring-period` | 摘要不加句号 | warn | 是 | docs/code-style.md § Docstring 规范 |
| `trailing-space` | 行尾无空格 | error | 是 | docs/code-style.md § 空行 |
| `eof-newline` | 文件末尾换行 | error | 是 | docs/code-style.md § 空行 |
| `filename-kebab` | 文件名 kebab-case | warn | 否 | docs/code-style.md § 代码源文件命名 |
| `name-snake` | 函数名连写 | warn | 否 | docs/code-style.md § 函数名 |
| `unicode-stack` | Unicode 不堆叠 | warn | 否 | docs/code-style.md § Unicode 标识符的使用边界 |
| `todo-priority` | TODO 带优先级 | info | 否 | docs/code-style.md § TODO: 语义 |
| `include-export` | include 与 export 成对 | warn | 否 | docs/code-style.md § include 与 export 成对且就近 |
| `module-name` | 入口文件同名 | warn | 否 | docs/code-style.md § 一个文件一个主算法 |
| `line-width` | 行宽上限 | info | 否 | docs/code-style.md § 排版对齐 |
| `autofix-guard` | 自动修正自检 | error | 否 | docs/rules.md § 怎么保证不改坏别人的代码 |
| `syntax-error` | 解析不了的文件 | error | 否 | docs/rules.md § 解析不了的文件整份不改 |

## markdown 规则（11 条）

| 规则 id | 中文名 | 严重级 | 可自动修 | 出处 |
| --- | --- | --- | --- | --- |
| `md-dollar-space` | 公式 $ 不带空格 | error | 是 | docs/md-style.md § 1.1 行内公式 |
| `md-double-backslash` | 宏不写双反斜杠 | error | 是 | docs/md-style.md § 5 禁止清单 |
| `md-escaped-dot` | 标题点不转义 | error | 是 | docs/md-style.md § 5 禁止清单 |
| `md-formula-span` | 公式不跨行 | warn | 否 | docs/md-style.md § 5 禁止清单 |
| `md-blank-table` | 表格前后空一行 | error | 是 | docs/md-style.md § 其他内容书写规范 |
| `md-blank-heading` | 标题前后空一行 | error | 是 | docs/md-style.md § 其他内容书写规范 |
| `md-blank-fence` | 代码段前后空一行 | error | 是 | docs/md-style.md § 其他内容书写规范 |
| `md-space-number` | 汉字数字间空格 | error | 是 | docs/md-style.md § 其他内容书写规范 |
| `md-space-code` | 行内代码两侧空格 | error | 是 | docs/md-style.md § 其他内容书写规范 |
| `md-list-line` | 列表正文占一行 | error | 是 | docs/md-style.md § 其他内容书写规范 |
| `md-paragraph-line` | 一段正文占一行 | error | 是 | docs/md-style.md § 其他内容书写规范 |

`md-paragraph-line` 管整段正文里手工折出来的续行，`md-list-line` 管列表条目的正文：缩进比条目正文深的续行、不缩进的「懒惰续行」都并，列表套列表时每层各自并自己那一条。两者共用一套并空格的口径：全角标点那一侧紧贴，汉字紧挨西文词、数字、行内代码时补一格，纯西文之间补一格。表格、围栏、引用块、标题、缩进代码、链接与脚注定义、行尾两个空格的硬换行都整行不碰；列表条目正文里有图片、`$$` 公式的整条不动，行内公式 `$x$` 不算。这两条都不碰法律文本：`LICENSE`、`COPYING`、`NOTICE` 开头的文件整份放过——那些要逐字保留，重排一遍就等于改了原文。

公式四条只看正文：反引号包起来的片段是故意展示的反例，不算违规；围栏代码块整块跳过。

## 横幅那三条怎么机检

规范里「制表符」指的是 `┍ ┝ ┕` 这圈框线，不是 tab 字符（tab 归 `indent-tab` 管）：

| 规范要求 | 机检行为 |
| --- | --- |
| 框线不宜超过 82 列 | 顶行宽度 > 82 就报 error，只报不改 |
| 每行内容末尾在框内 | 内容行宽 > 顶行宽就报 error，只报不改 |
| 三行框线等宽 | `┍`、`┝`、`┕` 三行宽度不一致就报 error，只报不改 |

三条都只报不改：框里是人写的说明文字，自动补齐会替作者删字或添字；「内容居中」同理，右端补空格会被 `trailing-space` 打掉，所以机检只落「不超出」这一半。

## 运算符这条怎么机检

`space-binary` 只认**真正的二元运算符**，下面这些写法会被放过：

| 写法 | 处理 | 原因 |
| --- | --- | --- |
| `a .+ b`、`a .≤ b`、`a .== b` | 空格补在点外面，点不拆 | `.+` 是一个算子，拆成 `. +` 就编不过 |
| `a += 1`、`a .*= b`、`x &&= y`、`a ⊻= b`、`a ∘= b` | 不碰 | 复合赋值在规范里不归这条管，等号是副号的后缀 |
| `x^2`、`x ^ 2`、`r.^2` | 不碰 | 乘方两侧不检测空格 |
| `count(==('a'), s)` | 不碰 | 运算符在表达式起始处是「当值用」，加空格直接 ParseError |
| `@. a+b` | 只补 `+` 两侧，`@` 与 `.` 不动 | `@.` 是宏名，拆开就换了意思 |
| `@.a+b`、`@.(a+b)`、`@.[1,2]` | `@.` 后面补一个空格，`@` 与 `.` 仍不动 | 语法等价，但 `@.a` 读起来像宏 `@` 跟属性访问 `.a` |
| `x->x+1` | 补成 `x -> x + 1`，`-` 与 `>` 不拆 | `->` 是匿名函数写法，整段是一个算子 |
| `Dioid{max,+,Int}` | 不碰 | 花括号里的是类型参数，不是二元运算 |
| `function f(fn::F = <)` | 不碰（右侧无操作数） | 运算符当值用，右侧本来就没有操作数 |
| `c = a +`（行尾换行） | 不碰（右侧无操作数） | 续行符后面换行，不往行尾塞空格 |
| `Dict(:a=>1)` | 不碰 | `=>` 连着写就是键值对的意思 |
| `Base.:*(a, b)`、`∪(a, b)` | 不碰 | 运算符当函数名（加方法），不是运算 |
| `1.+2`、`2.-3` | 报 `float-literal`，不修 | 是 `1.0 + 2` 还是 `1 .+ 2` 只有作者知道 |
| `1.5.+x` | 补成 `1.5 .+ x` | 这里的点是广播点（前面已有小数点） |
| `1//2` | 不碰 | `//` 是有理数字面量，BINOPS 里排在 `/` 前面，整段认走 |
| `[16.0+0.0im  -4.0+4.0im]` | `-4.0` 那一列不碰 | 方括号内「左有空格、右贴紧」的 `+` `-` 是分列，补齐就两列并一列 |
| `markershape --> :auto` | 整串跳过 | 连着写的算子是一个自定义长算子，不许把后半个 `->` 单独补空格 |
| `s = : *`、`Base.:+` | 不碰 | 引用符号不是运算 |
| `import Base.*`、`Base.:*` | 不碰 | 点与名字贴紧、后面没有操作数时是限定访问，不是广播点 |
| `v.*w` | 按点算子补成 `v .* w` | 后面还有操作数，就是广播 |
| `0x1.d2a51dbd7194fp-6` | 不碰 | 十六进制浮点的 `p` 是指数标记，前一位是十六进制数字 |
| `@assert -0.5 <= a` | 不碰 | 宏名后面是一个新表达式，负号是一元的 |
| `@recipe IntervalPlot (interval,)` | 整行不碰 | 宏参数怎么切由宏自己解释，补空格就换了宏收到的参数个数 |
| `MIME"text/plain"()`、`r"\d+"` | 不碰 | 前缀字符串字面量与 `(` 之间的空是语法的一部分，删了就变 `MIME()` |
| `$dimension (1.0, 1)` | 不碰 | `$` 后面紧跟括号是插值，不是调用 |

乘方 `^` 两侧不检测空格：`x^2`、`x ^ 2`、`x.^2` 都不报。`a .<= 1` 由 `operator-ascii` 先转成 `a .≤ 1`，再由 `space-binary` 按点算子处理。

`space-call`（调用前不留空格）只删**真调用**前的空格，上面 `MIME"…"`、`$dimension (…)`、宏行三种情况整段放过；行内任何位置出现 `@` + 字母的行按宏行处理，整行不碰。

## 关键字参数简写这条怎么机检

逐字符走一遍，按括号层级记事：进 `(` 记一层、出 `)` 退一层，某一层见到 `;` 之后，这一层用 `,` 分开的每一段都试一次「`名字 = 名字`」。

| 写法 | 行为 | 理由 |
| --- | --- | --- |
| `f(x; a = a, b = b)` | 改成 `f(x; a, b)` | 分号之后，名字与变量同名 |
| `f(x;\n  a = a)` | 同样改（跨行也认） | 层级与项按字符算，不按行 |
| `f(x, a = a)` | 不碰 | 没有分号，缩成 `f(x, a)` 会变成位置参数 |
| `function f(; a = a)` | 不碰 | 定义处的 `= a` 是默认值，缩了变必填 |
| `f(x; a = b)` | 不碰 | 名字不同，缩不了 |
| `f(x; a = a + 1)` | 不碰 | 右边不是裸标识符 |
| `g(f(x; a = a); b = b)` | 两层各改各的 | 每层自己的 `;` 只管自己这一层 |

定义签名那一对括号是整体跳过的：`finddefs` 认出定义行，`parenspan` 取到它的左括号，这个下标不进待检集合（短定义 `f(; a = a) = …` 和多行 `function` 都算）。

## 空行这一条怎么机检

规范的表格给了若干位置，`blank-toplevel` 只认能机检的那几类：

| 位置 | 规范要求 | 机检行为 |
| --- | --- | --- |
| 结构体之间 | 3 行 | 逐对检查，不等于 3 就报 error 并补齐 |
| 有 docstring 的 `function` 之前 | 2 行 | docstring 首行算作定义起点，按 2 行查 |
| 没有 docstring 的 `function` 之前 | 2 行 | 同上 |
| 不写 `function` 的函数（`f(x) = …`）前后 | 任意 | 只要有一头是它就不查，0 行也行 |
| `module` 头后面 | 任意 | 不查 |
| 函数体内逻辑块之间 | 1 行 | 不检查（「逻辑块」没有客观边界） |

`struct` 与 `function` 相邻时按 2 行算——「结构体之间 3 行」只针对结构体与结构体。

## 排序即执行顺序

规则注册顺序就是执行顺序，分组的道理是「先摆平结构、再摆平列、最后擦白」：

1. 缩进与空行（`blank.jl`）——先让块结构成形；
2. 运算符与空格（`operators.jl`）——再让行内单空格；
3. 判空写法（`compare.jl`）——`isnothing` 是整段替换，放在空格定稿之后；
4. 调用与关键字空格（`spacing.jl`）；
5. 关键字参数简写（`kwarg.jl`）——先让 `=` 两侧的空格定稿，才认得准 `name = name`；
6. 成列对齐（`align.jl`）——列宽依赖前面的空格已定；
7. 签名拆分、调用并回与形参标注（`signature.jl`）；
8. 横幅与文件头（`banner.jl`）；
9. docstring（`docstring.jl`）；
10. 行尾空格与文件末尾换行（`polish.jl`）——排在前面会弄脏的行之后；
11. 命名类（`naming.jl`）——只报不改，放后面不影响版面；
12. 入口与行宽（`entry.jl`）；
13. markdown（`markdown.jl`）——走另一张注册表 `MDRULES`。

## 为什么不自动折长行

`line-width` 只报不改。按逗号把一次调用折成多行看起来机械，但遇到字符串拼接、宏调用、`do` 块时很容易改出语义不同的代码；宁可让人看到列号自己折，也不冒改坏的风险。

反方向的「并回一行」是可以自动改的：并只删空白，`joinspan` 只认「逗号 / 分号 / 左括号之后」的换行，运算符后面、字符串里面、注释里有换行就整段放弃，所以并完的 token 序列与原样完全一致。拆（`signature-multiline` 的正向）只作用在函数签名上，签名是「逗号分隔的纯参数表」，同样是安全的。

## 几处阈值

| 规则 | 阈值 | 说明 |
| --- | --- | --- |
| `line-width` | 120 列 | 整行超过 120 列报 info，只报不改 |
| `signature-multiline` | 90 列 | 签名超过 90 列才一行一个参数，并回一行放得下就并回去；只有一个参数时不拆 |
| `call-oneline` | 90 列 | 调用并成一行 ≤ 90 列就要求一行，超过就不管 |
| `name-snake` | 2 个下划线 + 10 字符 | 下划线 ≥ 2 且名字长于 9 字符时不提示 |

## 怎么保证不改坏别人的代码

这个库定型后要拿 `correct = true` 去改别的仓库，所以「改完语义不许变」是硬约束，靠下面这套东西守住：

1. **白名单式守卫**。规则只在认出「这确实是二元运算 / 确实是调用」时才动手，认不准就跳过：方括号里的分列空格、宏行、带点算子的限定访问、引用符号、自定义长算子、`///` 有理数、字符串与块注释里的内容，都整段不碰。
2. **改完重扫**。`correct = true` 时同一条规则改完再扫、扫到不再报；整张规则表也整轮重跑到文本不再变——后一条规则插了空行、挪了对齐列，前一条规则可能又有了活干，只跑一遍会留下「改完还报」。
3. **改完比语法树，而且是库自己在比**。`src/guard.jl` 把这道比较做进了运行时的修复循环（不只是测试里）：一条规则动手之前先存一份 `Meta.parseall` 的树，改完再取一份，逐层剔掉 `LineNumberNode` 后比对 `head` 与 `args`；对不上就**撤回这次改动**、文件保持原样，并报一条 `autofix-guard`（`error` 级，只报不改）。所以最坏情况是「没改」，不会出现「改完悄悄变了语义」。一批改动里只要混进一条会动语义的，就**退回逐条试**：坏的扔掉、其余照改，免得同一条规则在这个文件里的正经活被一起废掉（否则外面看见的就是「改完还报」）。文本本来就解析不干净（半截文件、比本解释器新的语法）时没有树可比，这项比对就无从谈起，于是改成**整份文件不动、只报第一处报错行**，见下一节。测试里另有一份同样的比法对刁钻样本逐个断言；审计时把这套比法跑在整机装好的真实第三方包上（`examples/audit-real.jl`），结果全部 `语法树不变`、护栏零误报。**解析不需要作用域**：`Meta.parseall` 只认语法，宏不展开、类型不查、名字不解析，所以「函数里用到的结构体没 `include` 进来」不影响比对——查名字、展开宏是 `eval` / `include_string` 那一步的事，跟这里无关。真正会让比对失效的只有「文本本身是半截的」。
4. **有意改语义表示的六条规则不进这个比较**（`SEMANTIC` 白名单）：`operator-ascii`（`!=`→`≠` 是别名，Symbol 不同）、`nothing-compare`、`kwarg-shorthand`、`docstring-indent`、`docstring-period`、`docstring-attach`（把脱挂的 docstring 重新挂回定义，就是它要做的事）。除这六条外，其余规则改完必须做到语法树一字节不差。
5. **幂等**。同一份文件连改两遍，第二遍一个字节都不许动；测试里对每条样本都断言这一点。
6. **文件形态的边角**：CRLF 文件改完仍是 CRLF（不混进裸 `\n`）、BOM 保留且只有一个、空文件保持空、只在末尾补一个换行、非法 UTF-8 不抛异常、字符串与块注释里的内容原样。
7. **`checkfile` 遇到 `.md` 自动转 `checkdoc`**：代码规则套到 markdown 上会把 URL 里的 `-`、`/`、`=` 全拆开，这是最贵的一种误伤，所以入口就分流。
8. **`checkfunction` 切片改，且先把片补完整**：只把那个函数（含 docstring）的行取出来单独跑规则，改完再拼回去。早先按「原行号区间」过滤，前面的规则一插空行，后面的轮次就改到函数外面去了。切片的坑在于「片可能是半截的」：`blockend` 只认行首的开块关键字，`f(x) =` 换行接函数体、`codeflavor = if …`、`tok = try … end` 这种把开块关键字写在值位置的行都会让它少算一层，切出来的函数片缺最后一个 `end`。拿这种片去比语法树，`astof` 只返回 `nothing`，护栏就静默失效了——在一批真实包上实测，有名字的函数片里约 7% 是这种半截片。现在切片先往外扩到能解析为止（上限 400 行），扩不到就只报不改；复测同一批语料，`checkfunction` 逐函数改完后整文件语法树变 0 个。`blockdelta` 也补上了「开块关键字落在值位置」这一条（`=\s*(?:try|let|if|for|while|quote)`），条目边界不再提前收尾。整份文件自己解析不干净时切片根本不可信（缺一个 `end` 会把后一个函数吞进前一个，名字对上的「函数」其实不是它），所以 `checkfunction` 入口也先做一遍语法检查：解析不了就跟 `checkfile` 一样整份不动、只报那一处。

这套回归网已经落到 `test/runtests.jl`：`改完语法树不变`、`文件形态的边角`、`md 文件走 md 规则`、`只改点名的那一个函数`、`护栏拦得住坏规则`、`一批里混进一条坏改动：坏的拒改，其余照改`、`函数片扩到能解析为止`、`解析不了的文件整份不改，只报位置`、`调用加空格：只在坏文件上出现，整份拒绝` 九个 testset。`护栏拦得住坏规则` 拿一条故意把 `a + b` 改成 `a - b` 的假规则喂 `scanfile`，断言文本一个字节没动、并且报出一条 `autofix-guard`——护栏本身也被测着；`一批里混进一条坏改动` 测的是逐条退让：安全的那条改掉、危险的那条原样留着。

跨仓库审计的四支脚本在 `examples/` 下（`audit-corpus.jl` 刁钻语料、`audit-real.jl` 真实包整库改一遍、`audit-slices.jl` 专查 `checkfunction`、`audit-markdown.jl` 专管 markdown），用法写在各自文件开头，跑法与「输出怎么读」在 `README.md § 怎么跑审计`。硬指标是「语法树变了的 0 个」与「解析不了却被动过的 0 个」，不达标就以退出码 1 结束；「改完仍报」那一栏是告警栏——那些条目护栏认为改上去会动语义，主动没动，文件本身是安全的。

markdown 那边没有语法树可比，用的是另一套等价的说法：改前改后都去掉所有空白字符，两串必须逐字相同（并行、补空格、插空行本来就只动空白），再加上「块结构不变」与「改完收敛」，三条都由 `audit-markdown.jl` 在本机真实文档上验。

## 已知边界

**插值里再套引号的字符串会漏掩。** 掩码视图（`src/source.jl`）逐字符标「这是代码还是注释/字符串」，遇到 `"$(isnan(x) ? "N/A" : "$(round(y)) μs ($(z) bytes)")"` 这种「字符串里插值里又有字符串」的写法，内层引号之后的那段会被当成代码。个别空白类规则于是在字符串内容里报出违规（真实语料里有：`simple_benchmarks.jl` 那行 `μs (`）。改上去就是把字符串内容改了，护栏当场比对语法树、发现变了就撤回，文件一个字节不动，只在报告里多一条告警。要彻底修得把掩码换成真正的分词，暂时按「只多报、不改坏」处理。

**`SEMANTIC` 六条不比语法树**（`operator-ascii`、`nothing-compare`、`kwarg-shorthand`、三条 `docstring-*`）：它们有意改变语义表示，所以拿不到这层保护；每条的正反例都在测试里单列。

## 解析不了的文件整份不改

源文件自己解析不干净——函数体少了最后的 `end`、文件是半截的、用了比本机解释器更新的语法、真的手误——这时一律 **整份文件一个字节都不动**，只报一条 `syntax-error`（`error` 级、只报不改）指到第一处报错的行：

```
✗ M.jl 解析不了的文件 （docs/rules.md § 解析不了的文件整份不改）
  13 │ end
  ╵ 第 13 行附近解析不了（Expected `end`）；整份文件不改，请先修好语法
```

为什么不像有些工具那样「先把还能认的部分修了」：

- **改一半比不改更让人困惑**。用户拿到文件，发现前面几处风格变了、后面没变，第一反应是「谁动过我的文件」，对着 diff 找半天，比原来更难读。`gofmt`、`rustfmt` 遇到解析不了的文件也是整文件拒改，这是共同的行业做法。
- **结构已经不可信，切片会认错**。缺一个 `end` 时 `Meta.parseall` 会把后一个函数吞进前一个：三个函数、中间那个缺 `end`，条目表里只剩 `module M`、`f1`、`f2`（`f3` 并进 `f2`）。按这种条目去改「f3」，改到的是别人的函数。反过来，「损坏点之前的部分总能改吧」也不行——那正好就是「改一半」。
- **没有语法树可比，护栏等于失效**。`astof` 返回 `nothing` 时，上一节第 3 条那套「改完比树」没有基准，任何改动都是无保护作业。

第一处报错的位置这么找：`Meta.parseall` 正常返回时并不抛异常，而是把 `:error` / `:incomplete` 节点塞进树里，所以先看有没有这类节点；有就沿最近的 `LineNumberNode` 往下找第一个，把它的 `Base.Meta.ParseError` 拆出一行原因（`Expected \`end\`` 这种）放进报告；`Meta.parseall` 自己抛异常（很早就失败）时退回「第 1 行」。

这条不受 `only` / `skip` 拦：它不是一个可被点播的风格检查，而是「这份文件没资格被改」的说明，不给这行字，用户只会看到「什么都没发生」。

顺带两个后果，记在这里：

- `float-literal` 的命中目标（`1.+2`、`2.-3`）本身在 Julia 里就是语法错误，这类文本现在整份拒改，所以这条走文件入口报不出来；诊断价值由 `syntax-error` 接了过去——Julia 自己的话更准（`ambiguous \`.\` syntax; add whitespace to clarify`）。规则留着：切片的内部路径还要它，测试里也直接喂视角验证行为。
- `space-call` 的目标 `f (a)`、`E [q]` 同样编不过，但它在**能解析**的代码里也会被认出来：`x isa (T)`、`public bar, Fruit` 这种并置调用，删掉空格意思就变了。`isa` 已单列进 `INFIXWORDS` 让开（它既能中缀又能当函数，所以没进 `KEYWORDS`）；剩下这类命中都靠护栏兜住——语法树一变就当场撤回、一个字节不动，落进审计的「改完仍报」。