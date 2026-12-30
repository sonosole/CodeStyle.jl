# CodeStyle.jl

一个独立的 Julia 代码规范检查 / 自动修正库。规范来自本仓库 `docs/code-style.md` 与
`docs/md-style.md`：**报错时一定连出处一起打印**，`correct = true` 时按规范直接改。
它不认识任何具体项目——只认上面两份文档里写下的规则，可以直接拿到任何 Julia 仓库上用。

## 安装

```julia
using Pkg
Pkg.develop(path = "https://github.com/sonosole/CodeStyle.jl")
```

依赖只有标准库 `Unicode`（算东亚宽字符的显示宽度），Julia ≥ 1.9。

## 四级入口

四个检查函数都带 `correct::Bool = false`，改的层级就是入口的层级：

```julia
using CodeStyle

# 1 全部：给一个根目录，.jl 走代码规则、.md 走 markdown 规则
check("D:/repos/SomePkg")
check("D:/repos/SomePkg"; correct = true)

# 2 只改某个文件夹（只收 .jl）
checkdir("src"; correct = true)

# 3 只改某个文件
checkfile("src/kernel.jl"; correct = true)
checkdoc("docs/notes.md"; correct = true)

# 4 只改某个函数（行区间按定义算，含它的 docstring）
checkfunction("src/kernel.jl", "solvesystem"; correct = true)
```

`check(target)` 是自动分派：目录走 `checkall`，`.md` 走 `checkdoc`，其余走 `checkfile`。

其余关键字参数：

| 参数                    | 作用                                                                              |
| ----------------------- | --------------------------------------------------------------------------------- |
| `correct::Bool = false` | `true` 就按规则改文件，改完再复扫到这条规则不再报                                 |
| `only`                  | 只跑一条（`only = :space-binary`）或一组（`only = [:space-binary, :space-call]`） |
| `skip`                  | 跳过若干条规则                                                                    |
| `quiet::Bool = false`   | 不打印报告，只返回违规列表                                                        |
| `sev = :all`            | 只打印某一层：`:error` / `:warn` / `:info`，缺省 `:all` 全印                       |

返回值是 `Vector{Violation}`，`correct = true` 时返回的是**改完之后仍然剩下的**违规，所以「改干净了」的表现就是返回空数组。

`sev` 只影响打印，不影响 `correct`：抹掉哪一层都还是照规矩改。末尾的合计永远按全部
违规算，`sev ≠ :all` 时另外多印一行「只看 xxx，共 N 处」。

```julia
checkdir("src"; sev = :error)   # 只把 error 印出来，警告和提醒先咽掉
```

## 命令行

```powershell
julia --project=. -m CodeStyle src
julia --project=. -m CodeStyle src/kernel.jl --correct
julia --project=. -m CodeStyle src --warn
```

开关：`--correct` 边报边改，`--error` / `--warn` / `--info` 只印那一层。

## 报告长这样

```
── src/kernel.jl ──
✗ src/kernel.jl 二元运算符空格 （docs/code-style.md § 空格）
   42 │     t = n+1
  ╵ 二元运算符 + 两侧各留一个空格
! src/kernel.jl 形参带类型 （docs/code-style.md § 函数输入尽量有类型）
    7 │ function step(a, b)
  ╵ 形参 a 缺类型标注，写成 a::T
┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
│ 合计 2 处：error 1 / warn 1 / info 0 │
┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙
```

一条违规印三行：**哪条错 + 出处**、那一行源码、怎么改。文件名只出现一次，后面紧接着错因和规范出处（`（docs/… § …）`），不再把 `路径:行:列` 重复两遍。

末尾那个框是本次检查的汇总，框宽跟着内容走，计数按层级上色。

层级靠颜色分开：**红 error、黄 warn、蓝 info**，标记、规则名、指示行、汇总计数都上色。
输出到管道或文件时自动退成纯文本（框线照样在）；想强制上色用 `CLICOLOR_FORCE=1`，想关掉用 `NO_COLOR=1`。

## 规则清单

35 条代码规则 + 10 条 markdown 规则，逐条对应到规范小节，见
[docs/rules.md](docs/rules.md)。自查清单：

```julia
rules()     # 代码规则
mdrules()   # markdown 规则
ruleof(:space-binary)   # 单条的元信息（标题、出处、严重级、能否自动修）
```

## 设计取舍

- **只读视图**：先把注释、字符串、字符字面量、反引号命令掩成空格，长度不变，于是所有规则按行做正则既不会误伤字符串内容，列号也保持不变。
- **认行尾符**：CRLF 文件里的 `\r` 归入换行符、不算行内容，所以 `::`/`#` 对齐不会被
  那个 `\r` 顶歪；插入空行、拆签名、补末尾换行都照文件自己的换行符写，改完仍是 CRLF。
- **能修的才修**：起名（`name-snake`、`filename-kebab`）、补类型（`arg-typed`）、
  折长行（`line-width`）一律只报不改——这些改法要人来定。
- **判空只看长短**：`x === nothing` 里名字只有一个字符就保持原样，名字一长才换成
  `isnothing(x)`；`!==` 换成 `!isnothing(x)`。
- **空行分档**：结构体之间 3 行、其余顶层定义之间 2 行；只要有一头是 `f(x) = …` 这种
  不写 `function` 的定义就不查，0 行也行；`module` 头后面也不查。
- **拆签名只看宽度**：函数签名那一行超过 90 列才要求一行一个参数，参数个数不参与判断，所以 `function WFST(::N, ::N, ::I, ::O, ::W) where {N, I, O, W}` 一行写完是对的。
  反过来，**并回一行 ≤ 90 列的签名必须并回去**，调用同理（`call-oneline`）：
  `append!(out, checkdoc(f; correct, only, skip, quiet, sev))` 就是一行，拆开写的会被并回。
- **module 里照样查**：模块体不再被当成一个整块跳过，里面的函数名、形参、空行都会检查。
- **横幅只报不改**：`docs/code-style.md` 里的「制表符」指 `┍ ┝ ┕` 那圈框线，所以查的是框宽不超 82 列、内容不出框、三行框线等宽；框里是人写的说明文字，自动补齐等于替作者删字。
- **运算符认边界**：`a .+ b` 是点算子、`a += 1` 是复合赋值、`count(==('a'), s)` 里的
  `==` 是当值用、`@.` 是宏名——这四种都不按「二元运算符两侧留空格」处理，否则会把代码改成
  `a . + b` 或直接 ParseError。乘方反过来要贴紧：`x^2`、`x.^2`。
  `@.` 自身不拆，但它后面要空一格：`@.a + b` 报错并补成 `@. a + b`（`macro-dot-space`）。
  `1.+2` 这种浮点字面量后接运算符只告警不改（`float-literal`），是加还是广播只有作者知道。
  另外 `->` 只补两侧空格、`-` 与 `>` 绝不拆；`{}` 里的类型参数、运算符当函数名
  （`Base.:*`、`∪`）、字典的 `=>`、运算符当值用、行尾续行的运算符都不补空格；
  `^` 两侧完全不查，`⊻=`、`∘=` 这类复合赋值的等号也不碰。
- **关键字参数只留名字**：调用处 `f(x; a = a)` 缩成 `f(x; a)`（Julia 1.5 起支持），但只在分号之后认，且定义处 `f(; a = a)` 不碰——前者缩了会变成位置参数，后者缩了会从「可选」变「必填」。
- **改完复扫**：`correct = true` 时同一条规则循环改到不再报（上限 6 轮），并且整张规则表也整轮重跑到文本不再变——后一条规则插了空行、挪了对齐列之后，前一条规则可能又有了活干，只跑一遍会留下「改完还报」的残留。
- **认不准就不动手**：这条库要拿去改别人的仓库，所以凡是「可能是代码、也可能不是」的写法
  一律跳过：方括号里的分列空格（`[a  -b]`）、宏行（宏参数怎么切由宏自己解释）、
  `import Base.*` 这种限定访问、`: *` 引用符号、`-->` 自定义长算子、`1//2` 有理数、
  `MIME"text/plain"()` 前缀字符串、`var"…"::T` 这种字符串后跟 `::`、块串收尾的那行三引号、
  字符串与块注释里的内容，都原样保留。
- **改完比语法树，库自己也比**：`src/guard.jl` 把这层比较做进了运行时的修复循环——
  一条规则动手之前先存一份 `Meta.parseall` 的树，改完再取一份，剔掉 `LineNumberNode`
  后逐层比 `head` 与 `args`；对不上就撤回这次改动、报一条 `autofix-guard`，文件保持原样。
  所以拿着 `correct = true` 去改别人的仓库，最坏结果是「这次没改」，不会是「改完语义变了」。
  测试里另有同一套比法跑刁钻样本；审计时跑在 41 个真实第三方包的 470 个 `.jl` 上，结果 `470/470 语法树不变`、护栏零误报。有意改变语义表示的六条规则（`operator-ascii`、
  `nothing-compare`、`kwarg-shorthand`、三条 `docstring-*`）列在 `SEMANTIC` 白名单里，不进这个比较；其余纯空白规则必须做到一字节不差。
- **解析不了的文件整份不改**：源文件自己就解析不干净（少了 `end`、半截文件、比本机解释器新的
  语法）时，`correct = true` 也一个字节都不动，只报一条 `syntax-error` 指到第一处报错行——
  改一半会让人回去看时前后风格不一致，而且缺 `end` 时函数边界已经认错（后一个函数会被吞进
  前一个），没有语法树可比，护栏等于失效。`gofmt`、`rustfmt` 也是整文件拒改。
- **幂等**：同一份文件连改两遍，第二遍一个字节都不动。
- **入口分流**：`checkfile` 收到 `.md` 会自动转 `checkdoc`——代码规则套到 markdown 上
  会把 URL 里的 `-`、`/`、`=` 全拆开。`checkfunction` 是把那个函数的几行切出来单独改、
  改完拼回去，所以函数外一个字节都不会动；切片先往外扩到「这片自己解析得干净」为止
  （`x = if …` 这种行内开块会让块尾少算一行，片就缺个 `end`），扩不到就只报不改。
- **解析不需要作用域**：比语法树用的 `Meta.parseall` 只认语法，宏不展开、类型与名字不查，所以函数里引用没 `include` 进来的结构体、没定义的宏，都不影响解析；只有文本本身是半截的
  才解析不了。
- **自己给自己写文档**：`src/` 里每个函数、每个结构体、每个常量都带 docstring，按 `docs/code-style.md § Docstring 规范` 来：签名行缩进四格、一句话摘要用祈使句且
  不加句号、有输出的例子连真实输出一起写；测试里有一项「`src/` 下没有缺 docstring 的函数」。
- **自己过自己**：`Pkg.test()` 里包含「本仓库 `src/` 在自身规则下零违规」这一项。

## 怎么跑审计

`test/runtests.jl` 里那套是「每条规则的正反例」；真正要证明「拿去改别人的仓库不会出事」，靠 `examples/` 下这四个审计脚本。前三个都用库自己的 `CodeStyle.astof` / `CodeStyle.sameast` 比语法树，第四个管 markdown（那里没有语法树，改的只能是空白）。
**硬指标不达标就以退出码 1 结束**，可以直接挂 CI。四个都只往系统临时目录里写副本，不动你的文件、不联网。

```powershell
# 1 46 条刁钻语料：1//2、矩阵分列、--> 、MIME"…"()、十六进制浮点、宏后负号、==ₜ……
julia --project=. examples/audit-corpus.jl

# 2 本机真实的第三方包（默认 ~/.julia/packages 全跑，第二个参数可限文件数）
julia --project=. examples/audit-real.jl
julia --project=. examples/audit-real.jl "C:\Users\你\.julia\packages" 200

# 3 专查 checkfunction 那条路：切片能不能解析、改完整文件语法树变不变
julia --project=. examples/audit-slices.jl

# 4 markdown：只许动空白、块结构不许塌、改完要收敛（第三个参数可限文件数）
julia --project=. examples/audit-markdown.jl 200
```

怎么读输出、什么叫失败，每个脚本开头的注释块里都写全了；这里只记硬指标：

| 脚本                | 正常输出                                                                       | 硬指标               |
| ------------------- | ------------------------------------------------------------------------------ | -------------------- |
| `audit-corpus.jl`   | `语料 46 条，问题 0 条`                                                        | 问题 0               |
| `audit-real.jl`     | `语法树不变的 N 个，变了的 0 个，解析不了整份拒绝的 M 个`                       | 变了的 0、被动过的 0 |
| `audit-slices.jl`   | `checkfunction 改动了 N 个文件，整文件语法树变了的 0 个`                        | 变了的 0             |
| `audit-markdown.jl` | `动过的 N 个；非空白字符变了 0；第二轮还改 0；块结构变了 0`                     | 三项全 0             |

`audit-real.jl` 对「解析不了整份拒绝」的那 M 个文件也会真跑一遍再比字节：
`correct = true` 之后字节没变才算过，有一处被动过就是事故。
`audit-markdown.jl` 的「只许动空白」是这么比的：改前改后都去掉所有空白字符，两串必须逐字相同——并行、补空格、插空行都只动空白，一旦有非空白字符变了，就是真删了字。

`audit-real.jl` 的「改完仍报」那一栏**不判失败**：那些条目都带着自动修正，但护栏算过、
改上去语法树会变，于是当场撤回、别的照改——文件是安全的，只是这几处没动。它是个告警栏，数字越少越好，涨了就说明有规则在别人代码上认错了。
`audit-slices.jl` 里「扩片后仍解析不干净」那几个同样不算失败——它们走的是「只报不改」；
`audit-real.jl` 里各规则的命中数用来看「谁想在别人代码上动刀、动多少刀」，新加规则时先看这个数心里有底。

## 目录

```
src/CodeStyle.jl      模块入口，只做 include + export
src/source.jl         源码视图：字符下标、行区间、代码掩码
src/rule.jl           Violation / Rule / 注册表 / 规则筛选
src/defs.jl           轻量定义解析：块边界、顶层条目、签名实参
src/layout.jl         版面视图：括号深度、续行、结构体区间、重建行
src/fix.jl            按 span 拼接修复
src/report.jl         报告与出处打印
src/guard.jl          自检护栏：改完比语法树，变了就撤回
src/query.jl          四级入口 + 目录遍历 + 命令行
src/rules/*.jl        各条规则，注册顺序 = 执行顺序
docs/code-style.md    代码规范（规则出处）
docs/md-style.md       markdown / LaTeX 规范（规则出处）
docs/rules.md         规则 → 规范小节 对照表
test/runtests.jl      逐条规则的正反例 + 四级入口 + 自检
examples/audit-corpus.jl  审计：46 条刁钻语料，改完比语法树、比收敛
examples/audit-real.jl    审计：本机真实第三方包整库改一遍，比语法树
examples/audit-slices.jl  审计：函数片能不能解析、checkfunction 改完整文件语法树变不变
examples/audit-markdown.jl 审计：markdown 只许动空白、块结构不塌、改完收敛
```
