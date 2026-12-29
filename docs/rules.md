# 规则与出处对照表

`docs/code-style.md` 定 Julia 代码规范，`docs/md-style.md` 定 markdown / LaTeX 规范。
本库把两份文档拆成可机检的条目，每条规则的「出处」直接指向对应小节——报告里印出来的
`出处  path:line:col  ←  docs/xxx.md § 小节` 就是这张表里的那一列。

严重级：`error` 挡路、`warn` 该改、`info` 提醒。「可自动修」为「是」的规则在
`correct = true` 时会直接改写文件；为「否」的只报不改（改法得人来定，比如起名）。

## 代码规则（31 条）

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
| `struct-align` | 结构体字段对齐 | error | 是 | docs/code-style.md § 对齐 |
| `assign-align` | 赋值对齐 | warn | 是 | docs/code-style.md § 对齐 |
| `comment-align` | 行尾注释对齐 | warn | 是 | docs/code-style.md § 对齐 |
| `signature-multiline` | 签名一行一参 | error | 是 | docs/code-style.md § 函数参数很多的 |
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

## markdown 规则（9 条）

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

公式四条只看正文：反引号包起来的片段是故意展示的反例，不算违规；围栏代码块整块跳过。

## 横幅那三条怎么机检

规范里「制表符」指的是 `┍ ┝ ┕` 这圈框线，不是 tab 字符（tab 归 `indent-tab` 管）：

| 规范要求 | 机检行为 |
| --- | --- |
| 框线不宜超过 82 列 | 顶行宽度 > 82 就报 error，只报不改 |
| 每行内容末尾在框内 | 内容行宽 > 顶行宽就报 error，只报不改 |
| 三行框线等宽 | `┍`、`┝`、`┕` 三行宽度不一致就报 error，只报不改 |

三条都只报不改：框里是人写的说明文字，自动补齐会替作者删字或添字；「内容居中」同理，
右端补空格会被 `trailing-space` 打掉，所以机检只落「不超出」这一半。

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

乘方 `^` 两侧不检测空格：`x^2`、`x ^ 2`、`x.^2` 都不报。`a .<= 1` 由 `operator-ascii`
先转成 `a .≤ 1`，再由 `space-binary` 按点算子处理。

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
5. 成列对齐（`align.jl`）——列宽依赖前面的空格已定；
6. 签名拆分与形参标注（`signature.jl`）；
7. 横幅与文件头（`banner.jl`）；
8. docstring（`docstring.jl`）；
9. 行尾空格与文件末尾换行（`polish.jl`）——排在前面会弄脏的行之后；
10. 命名类（`naming.jl`）——只报不改，放后面不影响版面；
11. 入口与行宽（`entry.jl`）；
12. markdown（`markdown.jl`）——走另一张注册表 `MDRULES`。

## 为什么不自动折长行

`line-width` 只报不改。按逗号把一次调用折成多行看起来机械，但遇到字符串拼接、宏调用、
`do` 块时很容易改出语义不同的代码；宁可让人看到列号自己折，也不冒改坏的风险。

## 几处阈值

| 规则 | 阈值 | 说明 |
| --- | --- | --- |
| `line-width` | 120 列 | 整行超过 120 列报 info，只报不改 |
| `signature-multiline` | 90 列 | 函数签名那一行超过 90 列才要求一行一个参数 |
| `name-snake` | 2 个下划线 + 10 字符 | 下划线 ≥ 2 且名字长于 9 字符时不提示 |