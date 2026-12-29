# Julia 代码规范与风格

> 核心原则就是美观，对齐人类审美，让眼睛看着舒服有节奏

## 概括

底层习惯，决定了整个仓库的观感：

### 一个文件一个主算法

文件名就是分类信息，入口 `XXPkg.jl` 只做 `include` + `export`。

### 数学符号直接进代码

`∈`、`≠`、`≤`、`ϵ`、`T₁`、`Φ`、`c̄` 都是标识符的一部分。例如for循环里的 in 用 ∈，!= 用 ≠，!== 用 ≢， <= 用 ≤，>= 用 ≥

### 排版对齐

用例参数都靠空格对齐成列。

单行不超过 120 列（`WIDTHLIM = 120`），超了只报不改，由人来决定从哪里折行。

### 函数输入尽量有类型

不好的示例：

```julia
area(r) = 2π * r^2
```

好的示例：

```julia
area(r::Real) = 2π * r^2
```

方便代码审查, 并且类型也是约束的一部分。

### 函数参数很多的：每一行一个参数，首字母对齐

判断标准是**整行宽度**：函数签名那一行不超过 90 列就一行写完，参数多也不拆；
超过 90 列才改成一行一个参数。下面这种写法是对的，不用拆：

```julia
function WFST(::N, ::N, ::I, ::O, ::W) where {N, I, O, W}
    # codes...
end
```

糟糕的写法例如挤在一起的（这一行已经超了 90 列）：

```julia
function examplef(scene::Scene, src::Source, mics::MicArray, spec::SimSpec;
                  order::Integer = 3, bouncemax::Integer = 7)
    # codes...
end
```

应该改为一行一个参数，并且参数首字母对齐：

```julia
function examplef(scene::Scene,
                  src::Source,
                  mics::MicArray,
                  spec::SimSpec;
                  order::Integer = 3,
                  bouncemax::Integer = 7)
    # codes...
end
```

这条是双向的：**已经拆开的签名，并回一行不超过 90 列就要并回去**。上面那段
`examplef` 里参数名改短之后并回 78 列，就得写成一行；签名占几行由宽度决定，
不是「一旦拆开就永久拆开」。

只有一个参数时例外：整行再宽也不拆——拆了 `function f(\n    x::T\n)` 跟一行写没区别，
硬拆只是把换行挪个地方，所以这种情况交给 `line-width` 报列数，签名规则不动它。

### 调用：能一行就一行

调用（含构造函数、宏调用）的括号也是一样：**并成一行不超过 90 列就不许拆**。
这种并回一行只有 66 列，却留了个换行，要改：

```julia
append!(out, checkdoc(f; correct, only,
                      skip, quiet, sev))
```

改成：

```julia
append!(out, checkdoc(f; correct, only, skip, quiet, sev))
```

只并「逗号 / 分号 / 左括号之后」的换行——那里换行纯粹是排版，压成空格（左括号后
连空格都不留）不改语义。运算符后面、字符串里面、注释里的换行一律不动：

```julia
total = a +                 # 运算符后面换行：不动
        b

f(a,  # 说明                # 参数里有注释：不动
  b)
```

并完超过 90 列的也不并——那种宽度留给作者自己决定怎么摆。定义签名那一对括号归上面
那条「函数参数很多的」管，调用里如果出现定义签名（比如默认值里嵌一个匿名函数），
按内层调用处理。

### 函数的注释里保留参数类型

例如一个完整的带文档的代码为：

```julia
"""
    linearwfsa(text::String; dlm::String=" ", wtype::DataType=Float64)

Return a linear **WFSA** by the labels in `text`
"""
function linearwfsa(text::String; dlm::String=" ", wtype::DataType=Float64)
    # codes...
end
```

### 代码内调用链很长的，可以分临时变量写

一个不好的写法示例：

```julia
for k ∈ 0:5
    push!(head, spinpart(partmesh([boxpart(r * 0.55, 0.0, 0.034, r * 1.10, 0.005,
                                                   0.005; mat = mm)]),
                                 yaw = π * k / 3))
end
```

应该改为

```julia
for k ∈ 0:5
    vecboxpart = [boxpart(r * 0.55, 0.0, 0.034, r * 1.10, 0.005, 0.005; mat = mm)]
    push!(head, spinpart(partmesh(vecboxpart), yaw = π * k / 3))
end
```

先给中间结果起名字。凡是**临时变量能顶掉一层括号、而且这一层有自己的语义**就拆出来。

### 函数内代码分行

如果分行能有助于理解或者更有对齐的节奏感那么就分，一个不好的示例：

```julia
function yawrotate(m::Mesh, θ::Real; about::Vec3 = Vec3(0.0, 0.0, 0.0))
    c, s = cos(θ), sin(θ)
    rot = function (v::Vec3)
        x, y = v.x - about.x, v.y - about.y
        return Vec3(about.x + c * x - s * y, about.y + s * x + c * y, v.z)
    end
    return Mesh([rot(v) for v ∈ m.vertices], copy(m.faces); material = copy(m.material))
end
```

更应该改为

```julia
function yawrotate(m::Mesh, θ::Real; about::Vec3 = Vec3(0.0, 0.0, 0.0))
    c = cos(θ)
    s = sin(θ)
    function rot(v::Vec3)
        x = v.x - about.x
        y = v.y - about.y
        return Vec3(about.x + c * x - s * y,
                    about.y + s * x + c * y, v.z)
    end
    return Mesh([rot(v) for v ∈ m.vertices], copy(m.faces); material = copy(m.material))
end
```

### 临时变量语义保持

在下文中**多次**使用的临时变量如果能保留原始计算语义，就尽量保持，但是特别长的写法要避免，一个不好的写法

```julia
c = cos(θ)
s = sin(θ)
```

更好的写法

```julia
cosθ = cos(θ)
sinθ = sin(θ)
```

判据是「**变量名要能自述算法**」：`cosθ` 比 `c` 好、`sin0` 比 `s` 好、`cost` / `sint` 比 `ct` / `st` 好；但 `b1 = -2 * cos0 / a0` 这种把整段系数提成临时变量、下文却只用一次就不必为了起名而拆, 写成 `b1 = -2 * cos(0) / a0` 更自然。

---

## 文件与目录组织

### 代码源文件命名

全部小写、较长的由几个名字组合的用连字符 `-` 分隔（kebab-case），不用下划线、不用驼峰

### 变体用后缀标明

比如一个算法检测图是否有环有递归与枚举两种写法，那么这样就是两个算法文件：

```
detectcycle-enumerate.jl
detectcycle-recursive.jl
```

---

## 模块入口

### include 与 export 成对且就近

规则：

- `include` 之后**立刻**写出该文件导出的名字，不集中到文件末尾统一 export。
- 同一语义组可以一行多个（逗号分隔），不同语义组一行一个 `export`。
- 只有真正要给的 API 才 export；

### 用横幅注释分组

```julia
#╭───────────────────────╮
#|─ sampling operations ─|
#╰───────────────────────╯
```

分组标题一律英文、小写、动名词/名词短语。横幅内文字居中对齐。横幅如果在包的入口文件中，那么其后紧接着要include的文件名。

不好的使用方法示例

```julia
#╭──────────────────────────╮
#|─ manifest io ────────────|
#╰──────────────────────────╯

include("io/manifest.jl")
export Manifest, writemanifest, readmanifest, tomldict
#╭──────────────────────────╮
#|─ wav io ─────────────────|
#╰──────────────────────────╯

include("io/wav.jl")
export WavFile, savewav, loadwav, readmono, wavfloat, channelmask, wavplay, wavplayer
```

应该改为

```julia
#╭──────────────────────────╮
#|────── manifest io ───────|
#╰──────────────────────────╯
include("io/manifest.jl")
export Manifest, writemanifest, readmanifest, tomldict

#╭──────────────────────────╮
#|───────── wav io ─────────|
#╰──────────────────────────╯
include("io/wav.jl")
export WavFile, savewav, loadwav, readmono, wavfloat, channelmask, wavplay, wavplayer
```

### 不导出但要说明

```julia
# inner usage only 🩲
include("xxx.jl")
```

这类注释用来解释「为什么它没有 export」，`🩲` 就是「仅内部使用」的标记。

---

## 函数命名、变量命名

### 函数名：小写、无下划线、动宾缩写

例如检测环函数就命名为 `detectcycle` ， 移除空格就 `rmblanks` , 读取 mp3 音频就是 `readmp3`

一个例外：下划线有两个及以上、且名字超过 9 个字符时不提示，因为这种长度和切分基本躲不开，
例如 `until_not_eps_states` 就原样保留（工具对这种名字不报警告）。

### 原地 / 非原地成对出现

对于需要管道化处理的原位计算函数，`!` 版**返回被修改的同一个对象** 而不是返回 `nothing`，例如

```julia
function addone!(x::Vector{T}) where T
    for i ∈ 1:length(x)
        x[i] += one(T)
    end
    return x
end


function times2!(x::Vector{T}) where T
    TWO = 2one(T)
    for i ∈ 1:length(x)
        x[i] *= TWO
    end
    return x
end
```

这样就可以管道化处理，例如： `times2!(addone!(rand(19970522)))`, 对于不需要管道化处理的数据，这原位计算可以返回 `nothing`。

### 函数命名与变量命名的其他约定

- 前导下划线 `_` 表示内部实现，或者可能是实验性的代码
- 参考实现加序号 `dfs2` `dfs3`（一般用于验证性目的）, 优化实现则不需要，例如 `dfs`
- 局部常量用全大写：`BEST`、`INDX`、`LAST`、`MAXSHOWN`。

### Unicode 标识符的使用边界

**允许**数学上唯一自然、且 ASCII 写法更啰嗦；

**不允许**堆叠：一个标识符最多一个符号类别（要么下标、要么希腊字母），不出现 `ϵ̂₁ₛ` 这类组合。

**双写原则**：任何 Unicode 名字都必须有 ASCII 等价物（函数 alias 或英文 docstring 解释），保证可搜索。

---

## 排版

总原则是看起来美观

### 对齐

（a）结构体字段: `::` 前后留空格，多行 `::` 以及字段后的注释符号 `#` 都要对齐，例如：

```julia
mutable struct Arc{D,I,O,W}
    next :: D  # state where this arc goes to
    i    :: I  # input label
    o    :: O  # output label
    w    :: W  # weight
end
```

「对齐」只要求成列，不要求留白最少：`::` 各自落在同一列、`#` 各自落在同一列就合规，
整块往右推（`#` 前面多留几格）同样合规；这种情况只报不改、也不会被挤回最短留白：

```julia
struct Note
    midi  :: Int16          # 音高，MIDI 号
    onset :: Float32        # 起点（拍）
    vel   :: Float32        # 力度（0–1，线性幅度系数）
end
```

（b）连续赋值：`=` 对齐成列

```julia
N = Tuple{N₁, N₂}
W = promote_type(W₁, W₂)
T = WFST{N, Li, Lo, W}()

E₁ = statesof(T₁); I₁ = startsof(T₁); F₁ = finalsof(T₁)
E₂ = statesof(T₂); I₂ = startsof(T₂); F₂ = finalsof(T₂)
```

（c）行尾注释：`#` 对齐到同一列

```julia
Q = Vector{N}()     # Vector as a Queue
S = Set{N}()        # States Set for checking existence
```

（e）Dict 字面量：`=>` 整齐排列，且前后各留一个空格

```julia
SUB = Dict{Char, String}(
    '0' => "₀",
    '1' => "₁",
    # ...
);
```

### 空格

- 单一的二元运算符两侧留空格：`w₁ * w₂` 。乘方不在此列，`x^3.4`、`x ^ 3.4` 都不查
- 比较与集合运算符同样留空格：`state ≤ L`、`q ∈ S`、`x ∉ visited`
- 函数调用、索引不加空格：`addarc(T, ...)`、`E[q]`、`states[node][arcidx]`
- 较短的范围不加空格：`1:n`、较长的范围加空格 `1 : 2 : plen-2`
- 关键字参数在定义处与调用处统一写 `名字 = 值`，`=` 两侧各一个空格

### 关键字参数简写

调用处「关键字名与传给它的变量同名」时只写关键字，不写 `= 变量`。这个写法
Julia 1.5 起支持，官方 *Julia 1.5 Highlights* 里叫 “Implicit keyword argument values”
（2020-08 发布）：

```julia
checkfile(target; correct, only, skip, quiet)          # 对
checkfile(target; correct = correct, only = only)      # 改成上一行
```

只有两个边界要守：

- **分号不可省**。`f(x, a = a)` 里那个 `a = a` 也是关键字实参，但缩成 `f(x, a)` 就变成位置参数，
  所以只有同一层括号里已经出现过 `;` 之后才允许简写。
- **定义处不简写**。`function f(; a = a)` 是「有默认值的可选关键字参数」，缩成 `f(; a)`
  就成了必填关键字参数，语义变了。

### 运算符的边界情况

- 带点的广播算子是**一个整体**，空格补在点外面，不能把点拆开：`a .+ b`、`x .≤ y`、`a .== b`；
  `r.^2` 这种乘方照旧贴紧（`x.^2`）， `@.` 也不能拆开 。
- 复合赋值不归「二元运算符两侧留空格」这条管：`a += 1`、`a .*= b`、`a ⊻= b`、`a ∘= b`
  一律原样保留——等号是副号后缀的一部分，补空格会拆成 `a ⊻ = b`。
- 乘方 `^` 两侧不再检测空格：`x^2` 和 `x ^ 2` 都不报，想贴紧或想留空由作者自己定。
- 运算符出现在**表达式的起始位置**时是「当值用」，两侧不能加空格：
  `count(==('a'), "sola")` 对，`count( == ('a'), "sola")` 直接 ParseError。
- `@.` 是宏名，写成 `@.` 后空一格再跟表达式：`@. a + b` 对，`@.a + b` 报错。
  `@` 与 `.` 之间绝不能被拆开，`@.` 本身是整体。（`@.a + b` 语法上合法，但读起来像宏 `@` 后面
  跟了个属性访问 `.a`，所以要求空格。）
- 浮点字面量后面紧跟运算符有歧义：`1.+2` 到底是 `1.0 + 2` 还是 `1 .+ 2`？这种写法只报不改，
  要么写成 `1.0 + 2`，要么写成 `1 .+ 2`；`1.5.+x` 里的点是广播点，可以自动补成 `1.5 .+ x`。
- `->` 是匿名函数的写法，也是一个**整体**：两侧补空格（`x -> x + 1`），但 `-` 与 `>` 之间永远不拆。
- 花括号里的**类型参数**不是二元运算，两侧不空：`Dioid{max,+,Int}`、`Tuple{typeof(+),Int}`。
- 运算符当值用、后面直接收尾（`) ] } , ;`）时，右侧不要求空格，但左侧不能与等号粘连：
  `function func(fn::Function = <)` 对，`= <)` 对，`=<)` 要改成 `= <)`。
- 运算符后面就**换行**时，右侧不要求空格（不往行尾塞空格），左侧照旧：

  ```julia
  c = a +
      b +
      x
  ```

- 运算符后面贴**下标/上标字母**时它是一个名字，不是运算：`==ₜ(_, _) = false`、`≤ₜ(a, b) = a ≤ b`
  里那串 `==ₜ`、`≤ₜ` 是标识符，两侧都不补空格（补了就劈成两半，语义直接崩）。
  判据是把这一串单摘出来解析成 `Symbol`，`x==y` 摘出来是表达式，照旧按二元运算查。
- `=>` 连着写是字典/键值对的意思，`Dict(:a=>1)` 原样保留，不当二元运算查。
- 二元运算符当**函数名**时左右都不空，例如 `Base.:≠(a, b) = ...`、`Base.:*(a, b) = ...`、
  `∪(a::T, b::T) where T = a ∪ b`（这三种都是加方法，不是运算）。
- `//` 是**有理数**的一个整体：`1//2` 不许拆成 `1 / / 2`。
- 矩阵、向量字面量里的**分列空格不是二元运算**：`[16.0+0.0im  -4.0+4.0im]` 里 `-4.0` 是新的一列，
  把 `+` `-` 两侧补齐会两列并成一列，语义直接变；方括号内「左边有空格、右边贴紧」的 `+` `-`
  一律不动。
- **自定义长算子**（`-->`、`<--`、`-=>` 这类连着写的算子）整串一起跳过：只要能拼成长算子，
  就不许把后半截 `->` 拎出来单独补空格。
- **引用符号**不是运算：`: *`、`: ?`、`Base.:+` 里那个符号前面是 `:` 就跳过（`::` 除外）。
- **限定访问**里的点不是广播点：`import Base.*`、`Base.:*` 里的点跟名字贴紧、后面又没有操作数，
  原样保留；`v.*w` 这种后面还有操作数的仍按广播点处理。
- 十六进制浮点的指数标记照旧贴紧：`0x1.d2a51dbd7194fp-6`、`0x1.8p3` 里的 `p` 别当成变量名。
- 宏后面紧跟的负号是**一元**的：`@assert -0.5 <= a` 里 `-0.5` 不加空格。
- `in` 既是关键字也是函数：`for x in y` 的 `in` 两侧本来就有空格，不用管；`in(key, v) = ...`
  是给 `in` 加方法，`in` 后面紧跟 `(` 也不许补空格。

### 与 `nothing` 比较

判空用 `isnothing(x)`，不要写成 `x === nothing`；但名字只有一个字符时保持原样：

```julia
x === nothing              # 保持，名字已经够短
isnothing(cfg.target)      # 对，替代 cfg.target === nothing
isnothing(names[i])        # 对，替代 names[i] === nothing
```

`!==` 同理：`y !== nothing` 写成 `!isnothing(y)`。理由是 `===` 把注意力从「判空」拽到「比较」上，名字越长越绕。

### 空行

| 位置                              | 空行数             |
| --------------------------------- | ------------------ |
| docstring 与 `function` 之间      | 0（紧贴）          |
| 函数体内逻辑块之间                | 1                  |
| 文件末尾                          | 最后一行代码后换行 |
| 连续空行上限                      | 3                  |
| 结构体之间                        | 3                  |
| 没有 docstring 的 `function` 之前 | 2                  |
| 有 docstring 的 `function` 之前   | 2                  |
| 不写 `function` 的函数之间        | 任意               |
| 不写 `function` 的函数与别人之间  | 任意（0 行也行）   |
| `module` 头后面                   | 任意               |

「不写 `function` 的函数」指 `name(args) = 表达式` 这种一行定义；它们前后空几行都不查，
一个空行都没有也不查，例如：

```julia
# corner cases of "add"
ˡᶜᵖʳᵉᶠⁱˣ(::Infstr, y::S) where S <:AbstractString = y
ˡᶜᵖʳᵉᶠⁱˣ(x::S, ::Infstr) where S <:AbstractString = x
```

### 分号：用于「压缩」是被允许的

如下，如果不用分号对齐压缩就要写成六行

```julia
E₁ = statesof(T₁); I₁ = startsof(T₁); F₁ = finalsof(T₁)
E₂ = statesof(T₂); I₂ = startsof(T₂); F₂ = finalsof(T₂)
```

## Docstring 规范

1.  **签名行**：四个空格缩进，与真实定义一致（含默认值）。
2.  **一句话摘要**：祈使句，`Add` / `Return` / `Create` / `Compose` 开头，句末不加句号。
3.  **展开说明**：可含编号列表 `1. 2. 3.` 或项目列表 `+`。
4.  `# Example`：julia 代码块，能直接粘进 REPL，有输出时连真实输出一起写。
5.  `!!! note`：使用限制、调试用途、前置条件。
6.  `!!! warn`：危险性提醒。
7.  `# References`：引用论文（书名用斜体）。

### 分派族的文档

同一函数多个方法时，只在「主方法」写完整 docstring，分派变体不重复写

---

## 注释风格

中文用全角标点，`，`、`：` 直接出现在注释里，不做半角化。

### 段落块注释 `#= ... =#`

用来解释，通常出现在算法核心之前：

```julia
#= ONLY the initial states with composable arcs
are collected for the subsequent while loop =#
```

```julia
#= every state shall only be went throught at most k times,
i.e. each path of the k-best-paths goes throught it at most once. so,
[1] terminate if any final state is extended k times and
[2] don't extend if any state is extended more than k times =#
```

特点：可以跨行、首行不空、用 `[1] [2]` 标号、用 `so,` / `i.e.` / `e.g.` 承接。

### 行内注释解释「这个变量是什么」

```
mutable struct Point
    x :: Float64  # x-axis position
    y :: Float64  # y-axis position
end
```

### emoji 作为语气标记写在注释里或者横幅里

| emoji   | 用法                                  |
| ------- | ------------------------------------- |
| ☝️ / 👇 | 指向下方的大段推演图 / 指回上文的结论 |
| 🍉      | 语法糖                                |
| 🍟      | 快餐类代码，很快就要删除              |
| 🐞      | 可能有 BUG                            |
| 💩      | 实现分糟糕但是能用                    |
| 🔩      | 修复 BUG 的提交                       |
| 🗑      | 提交删除代码                          |
| 🏅      | 提交 benchmark                        |
| 🤖      | 提交工作流                            |
| 🤬      | 吐槽代码写的差                        |
| 🥰      | 代码很优雅很喜欢                      |
| 😂      | 反直觉但可行                          |
| 😅      | 妥协/将就                             |
| 😵‍💫    | 逻辑很绕                              |
| 🩲      | 仅内部使用                            |

emoji 可以出现在注释/docstring，也可以出现在提交信息里。

### TODO: 语义

放在代码内或者文档内，表示需要下一步做的，加

- 🚀 第一优先级，要马上处理的
- 🚗 第二优先级，要尽快处理的
- 🚶 第三优先级，不着急处理的
  当然也可以不加优先级

```julia
# TODO: 🚀 when write big files, maybe should write by need
"""
    readbigfile(file::String)
Read a large file.
"""
function readbigfile(file::String)
    for line ∈ readlines(file)
        # TODO: 🚶 I should ....
        strs = split(line)
        for c ∈ strs
            # TODO: maybe ...
        end
    end
end
```

## 文件开头释义

用制表符围起来然后与后续的代码段空两行，例如：

```julia
# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   试听原型共用的小工具：连续音高、确定性噪声、带通
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  这是第一行...              ...末尾不要超出制表符
#  这是第二行...              ...末尾不要超出制表符
#  这是第三行...              ...末尾不要超出制表符
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


function xxx()
    # xxx codes ...
end
```

制表符不宜超过 82 个，内容要居中，每行内容末尾要在制表符以内。这里的「制表符」指上面这圈 `┍ ┝ ┕` 框线，不是缩进用的 tab 字符。如下是错误的示范：

```julia
# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   试听原型共用的小工具：连续音高、确定性噪声、带通、低通
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  这是第一行...              ...末尾超出制表符是不对的
#  这是第二行...         ...末尾不要超出制表符是对的
#  这是第三行...   ...末尾不要超出制表符且居中是对的
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


function xxx()
    # xxx codes ...
end
```
