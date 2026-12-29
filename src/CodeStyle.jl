# ┍━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┑
#   CodeStyle.jl —— 按 docs/ 里的两篇规范检查并修正 Julia 代码
# ┝━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┥
#  这是独立的通用库：不读任何具体项目的配置，也不假设任何目录布局
#  规则只认 docs/code-style.md 与 docs/md-style.md 里的条文，
#  每条规则都记着自己出自哪一节，报错时连出处一起打印
# ┕━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┙


module CodeStyle

using Unicode: textwidth

#╭──────────────────────────╮
#|────── source view ───────|
#╰──────────────────────────╯
# inner usage only 🩲 下面这组只给规则用，不导出名字
include("source.jl")
include("rule.jl")
include("defs.jl")
include("layout.jl")
include("fix.jl")
include("report.jl")
include("guard.jl")

#╭──────────────────────────╮
#|──────── rule set ────────|
#╰──────────────────────────╯
# inner usage only 🩲 规则文件只在加载时注册，不导出名字
include("rules/blank.jl")
include("rules/operators.jl")
include("rules/compare.jl")
include("rules/spacing.jl")
include("rules/kwarg.jl")
include("rules/align.jl")
include("rules/signature.jl")
include("rules/banner.jl")
include("rules/docstring.jl")
include("rules/polish.jl")
include("rules/naming.jl")
include("rules/entry.jl")
include("rules/markdown.jl")

#╭──────────────────────────╮
#|────────── api ───────────|
#╰──────────────────────────╯
include("query.jl")
export check, checkall, checkdir, checkfile, checkfunction, checkdoc
export Violation, rules, mdrules, ruleof

end # module CodeStyle
