# CodeStyle.jl

一个独立的 Julia 代码规范检查 / 自动修正库。规范来自本仓库 `docs/code-style.md` 与
`docs/md-style.md`：**报错时一定连出处一起打印**，`correct = true` 时按规范直接改。

它不认识任何具体项目——只认上面两份文档里写下的规则，可以直接拿到任何 Julia 仓库上用。

## 装

```julia
using Pkg
Pkg.develop(path = "D:/repos/CodeStyle.jl")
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

| 参数 | 作用 |
| --- | --- |
| `correct::Bool = false` | `true` 就按规则改文件，改完再复扫到这条规则不再报 |
| `only` | 只跑一条（`only = :space-binary`）或一组（`only = [:space-binary, :space-call]`） |
| `skip` | 跳过若干条规则 |
| `quiet::Bool = false` | 不打印报告，只返回违规列表 |

返回值是 `Vector{Violation}`，`correct = true` 时返回的是**改完之后仍然剩下的**违规，
所以「改干净了」的表现就是返回空数组。

## 命令行

```powershell
julia --project=. -m CodeStyle src
julia --project=. -m CodeStyle src/kernel.jl --correct
```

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

一条违规印三行：**哪条错 + 出处**、那一行源码、怎么改。文件名只出现一次，
后面紧接着错因和规范出处（`（docs/… § …）`），不再把 `路径:行:列` 重复两遍。

末尾那个框是本次检查的汇总，框宽跟着内容走，计数按层级上色。

层级靠颜色分开：**红 error、黄 warn、蓝 info**，标记、规则名、指示行、汇总计数都上色。
输出到管道或文件时自动退成纯文本（框线照样在）；想强制上色用 `CLICOLOR_FORCE=1`，
想关掉用 `NO_COLOR=1`。

## 规则清单

31 条代码规则 + 9 条 markdown 规则，逐条对应到规范小节，见
[docs/rules.md](docs/rules.md)。自查清单：

```julia
rules()     # 代码规则
mdrules()   # markdown 规则
ruleof(:space-binary)   # 单条的元信息（标题、出处、严重级、能否自动修）
```

## 设计取舍

- **只读视图**：先把注释、字符串、字符字面量、反引号命令掩成空格，长度不变，
  于是所有规则按行做正则既不会误伤字符串内容，列号也保持不变。
- **认行尾符**：CRLF 文件里的 `\r` 归入换行符、不算行内容，所以 `::`/`#` 对齐不会被
  那个 `\r` 顶歪；插入空行、拆签名、补末尾换行都照文件自己的换行符写，改完仍是 CRLF。
- **能修的才修**：起名（`name-snake`、`filename-kebab`）、补类型（`arg-typed`）、
  折长行（`line-width`）一律只报不改——这些改法要人来定。
- **判空只看长短**：`x === nothing` 里名字只有一个字符就保持原样，名字一长才换成
  `isnothing(x)`；`!==` 换成 `!isnothing(x)`。
- **空行分档**：结构体之间 3 行、其余顶层定义之间 2 行；只要有一头是 `f(x) = …` 这种
  不写 `function` 的定义就不查，0 行也行；`module` 头后面也不查。
- **拆签名只看宽度**：函数签名那一行超过 90 列才要求一行一个参数，参数个数不参与判断，
  所以 `function WFST(::N, ::N, ::I, ::O, ::W) where {N, I, O, W}` 一行写完是对的。
- **module 里照样查**：模块体不再被当成一个整块跳过，里面的函数名、形参、空行都会检查。
- **横幅只报不改**：`docs/code-style.md` 里的「制表符」指 `┍ ┝ ┕` 那圈框线，
  所以查的是框宽不超 82 列、内容不出框、三行框线等宽；框里是人写的说明文字，
  自动补齐等于替作者删字。
- **运算符认边界**：`a .+ b` 是点算子、`a += 1` 是复合赋值、`count(==('a'), s)` 里的
  `==` 是当值用、`@.` 是宏名——这四种都不按「二元运算符两侧留空格」处理，否则会把代码改成
  `a . + b` 或直接 ParseError。乘方反过来要贴紧：`x^2`、`x.^2`。
  `@.` 自身不拆，但它后面要空一格：`@.a + b` 报错并补成 `@. a + b`（`macro-dot-space`）。
  `1.+2` 这种浮点字面量后接运算符只告警不改（`float-literal`），是加还是广播只有作者知道。
  另外 `->` 只补两侧空格、`-` 与 `>` 绝不拆；`{}` 里的类型参数、运算符当函数名
  （`Base.:*`、`∪`）、字典的 `=>`、运算符当值用、行尾续行的运算符都不补空格；
  `^` 两侧完全不查，`⊻=`、`∘=` 这类复合赋值的等号也不碰。
- **改完复扫**：`correct = true` 时同一条规则循环改到不再报（上限 6 轮），
  避免「改完 A 又弄脏 B」的连锁。
- **自己过自己**：`Pkg.test()` 里包含「本仓库 `src/` 在自身规则下零违规」这一项。

## 目录

```
src/CodeStyle.jl      模块入口，只做 include + export
src/source.jl         源码视图：字符下标、行区间、代码掩码
src/rule.jl           Violation / Rule / 注册表 / 规则筛选
src/defs.jl           轻量定义解析：块边界、顶层条目、签名实参
src/layout.jl         版面视图：括号深度、续行、结构体区间、重建行
src/fix.jl            按 span 拼接修复
src/report.jl         报告与出处打印
src/query.jl          四级入口 + 目录遍历 + 命令行
src/rules/*.jl        各条规则，注册顺序 = 执行顺序
docs/code-style.md    代码规范（规则出处）
docs/md-style.md       markdown / LaTeX 规范（规则出处）
docs/rules.md         规则 → 规范小节 对照表
test/runtests.jl      逐条规则的正反例 + 四级入口 + 自检
```
