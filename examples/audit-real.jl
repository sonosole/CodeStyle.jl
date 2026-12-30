#= audit-real.jl —— 拿本机已装好的真实第三方包当语料，整库改一遍再比语法树

`audit-corpus.jl` 用的是人造语料；这个脚本用的是「别人写的、没打算给你改」的真实代码，
最能说明「拿去改别人的仓库会不会出事」。做法是：把每个 `.jl` 复制到临时目录，
`checkfile(...; correct = true)` 真改一遍，再比 `Meta.parseall` 前后的树；
另外再查一遍「改完还有没有可自动修的违规」（规则之间没收敛就是这个症状）。

怎么跑（在本仓库根目录下）：

    julia --project=. examples/audit-real.jl
    julia --project=. examples/audit-real.jl "C:\\Users\\你\\.julia\\packages" 200

- 第一个参数：包根目录，默认 `DEPOT_PATH[1]/packages`；每个包取最新的那个版本目录。
- 第二个参数：最多检查多少个文件，默认 `0` 表示全跑（包多时全跑要几分钟）。

依赖：只读本机 `~/.julia/packages`，不联网，也不改你的包（改的是临时副本）。
环境里一个包都没装过时打印「没找到包根目录」并以退出码 1 结束。

输出怎么读：

    包 41 个，文件 470 个
    ── 各规则在第三方语料上的命中数      ← 谁想在别人代码上动刀、动多少刀
      line-width            806
      ...
    语法树不变的 470 个，变了的 0 个，解析不了整份拒绝的 3 个
    改完之后仍报（可修）的条数：

硬指标只有两条，任意一条不达标就打印明细、留下出事的副本、以退出码 1 结束：

- **变了的 0 个**——改完的语法树必须和改之前一模一样。这条是底线，涨了就是真出事了。
- **解析不了却被动过的 0 个**——源文件自己解析不干净（缺 `end`、比本解释器新的语法）时，
  库按 fail-closed 整份不改、只报第一处报错行；这里会把这类文件真跑一遍再比字节，
  有一处被动过就是事故。

第三栏「改完仍报」是**告警栏，不判失败**：这些条目都带着自动修正，但改上去会让语法树变
（比如 `-3 .. -1` 这种宏参数里的贴边一元符号、块串里带 tab 的行），护栏当场撤回、
改别的照旧，所以文件是安全的、只是这几处没动。这一栏越少越好，看到它在动就该去看是哪条规则
在别人代码上认错了。真有改不收敛的规则，也会落在这里。

想只跑某几个包：改下面 `PICKS`（写包名即可，如 `["JSON", "Tables"]`）。
=#


using CodeStyle

#= 六条有意改语义表示的规则不参与比对，名单从库里取 =#
const SKIPR = collect(CodeStyle.SEMANTIC)

#= 想限定范围就填包名，留空表示包根目录下所有包都算上 =#
const PICKS = String[]


"""
    versiondirs(root::String, picks::Vector{String})

Return the newest version directory of every package to audit
"""
function versiondirs(root::String, picks::Vector{String})
    out = String[]
    isdir(root) || return out
    names = isempty(picks) ? sort(readdir(root)) : picks
    for name ∈ names
        d = joinpath(root, name)
        isdir(d) || continue
        vers = sort(filter(f -> isdir(joinpath(d, f)), readdir(d)))
        isempty(vers) && continue
        push!(out, joinpath(d, last(vers)))
    end
    return out
end


"""
    sourcefiles(pkgs::Vector{String})

Collect every `.jl` under the `src` and `ext` directories of the given packages
"""
function sourcefiles(pkgs::Vector{String})
    files = String[]
    for p ∈ pkgs
        for sub ∈ ("src", "ext")
            d = joinpath(p, sub)
            isdir(d) || continue
            for (dir, _, fs) ∈ walkdir(d)
                for f ∈ fs
                    endswith(f, ".jl") && push!(files, joinpath(dir, f))
                end
            end
        end
    end
    return sort!(files)
end


"""
    hitcounts(files::Vector{String})

Count how many findings each rule makes on the corpus, before any fixing
"""
function hitcounts(files::Vector{String})
    counts = Dict{Symbol, Int}()
    for f ∈ files
        for v ∈ checkfile(f; quiet = true)
            counts[v.rule] = get(counts, v.rule, 0) + 1
        end
    end
    return counts
end


"""
    runphase(files::Vector{String}, root::String, work::String)

Copy, fix and re-check every file; return what broke, what was refused and what did not converge
"""
function runphase(files::Vector{String}, root::String, work::String)
    bad      = String[]
    leftover = Dict{Symbol, Int}()
    nok      = 0
    nref     = 0
    touched  = String[]
    for (i, f) ∈ enumerate(files)
        text = read(f, String)
        rel  = relpath(f, root)
        dst  = joinpath(work, rel)
        mkpath(dirname(dst))
        write(dst, text)
        ex1 = CodeStyle.astof(text)
        if isnothing(ex1)
            #= 解析不了的文件按 fail-closed 该整份不动：这里不只跳过，
            #  而是真跑一遍再查字节，被改过就是事故 =#
            nref += 1
            checkfile(dst; correct = true, skip = SKIPR, quiet = true)
            read(dst, String) == text || push!(touched, rel)
            continue
        end
        checkfile(dst; correct = true, skip = SKIPR, quiet = true)
        got = read(dst, String)
        if CodeStyle.sameast(ex1, CodeStyle.astof(got))
            nok += 1
        else
            push!(bad, rel)
            write(dst * ".broken", got)
        end
        for v ∈ checkfile(dst; skip = SKIPR, quiet = true)
            isnothing(v.fix) || (leftover[v.rule] = get(leftover, v.rule, 0) + 1)
        end
        i % 100 == 0 && println("  ... 已跑 $i / $(length(files))")
    end
    return (ok = nok, bad = bad, ref = nref, touched = touched, left = leftover)
end


"""
    main(args::Vector{String})

Run the audit and return the process exit code
"""
function main(args::Vector{String})
    root  = isempty(args) ? joinpath(first(DEPOT_PATH), "packages") : args[1]
    limit = length(args) ≥ 2 ? parse(Int, args[2]) : 0
    if !isdir(root)
        println("没找到包根目录：$root")
        println("用法：julia --project=. examples/audit-real.jl [包根目录] [最多几个文件]")
        return 1
    end
    pkgs  = versiondirs(root, PICKS)
    files = sourcefiles(pkgs)
    if isempty(files)
        println("$root 下一个 .jl 都没有")
        return 1
    end
    limit > 0 && (files = files[1:min(limit, end)])
    println("包 $(length(pkgs)) 个，文件 $(length(files)) 个")

    println("\n── 各规则在第三方语料上的命中数")
    for (k, n) ∈ sort!(collect(hitcounts(files)); by = last, rev = true)
        println("  ", rpad(String(k), 22), n)
    end

    work = mktempdir()
    got  = runphase(files, root, work)
    println("\n语法树不变的 $(got.ok) 个，变了的 $(length(got.bad)) 个，" *
            "解析不了整份拒绝的 $(got.ref) 个")
    for b ∈ got.bad
        println("  ✗ 语法树变了 ", b)
    end
    for b ∈ got.touched
        println("  ✗ 解析不了却被动过 ", b)
    end
    println("\n改完之后仍报（可修）的条数（告警栏：护栏拒改，文件本身是安全的）：")
    for (k, n) ∈ sort!(collect(got.left); by = last, rev = true)
        println("  ", rpad(String(k), 22), n)
    end
    if isempty(got.bad) && isempty(got.touched)
        rm(work; recursive = true, force = true)
    else
        println("\n出事的副本留在 $(work)，看完记得删")
    end
    return isempty(got.bad) && isempty(got.touched) ? 0 : 1
end


exit(main(ARGS))
