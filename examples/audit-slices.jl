#= audit-slices.jl —— 专查 `checkfunction` 那条路：切片能不能解析、改完整文件变不变

`checkfunction(path, "函数名"; correct = true)` 只改一个函数：把那个函数的几行切出来
单独跑规则、改完再拼回去。这里有两个容易出事的点，这个脚本就是把它们量出来：

1. **切片是不是半截的**。`blockend` 只认行首的开块关键字，`f(x) =` 换行接函数体、
   `codeflavor = if …` 这种行内开块都会让它少算一行，切出来的片就缺最后一个 `end`。
   半截片解析不干净，语法树护栏在它上面会静默失效——所以 `checkfunction` 现在先把片
   往外扩到能解析（最多 400 行），扩不到就只报不改。
2. **改完整文件语法树变不变**。逐片比还不够，拼回去的整文件也得比一遍。

怎么跑（在本仓库根目录下）：

    julia --project=. examples/audit-slices.jl
    julia --project=. examples/audit-slices.jl "C:\\Users\\你\\.julia\\packages" 200

参数与 `audit-real.jl` 相同：包根目录（默认 `DEPOT_PATH[1]/packages`）、
最多几个文件（默认 0 全跑）。只读你的包，改的是临时副本，跑完即删。

输出怎么读：

    文件 470 个
    函数片 6259 个，有名字的 3074 个，扩片后仍解析不干净的 7 个
    ...
    checkfunction 改动了 237 个文件，整文件语法树变了的 0 个

「扩片后仍解析不干净」的那几个走的是「只报不改」，不算失败；
**整文件语法树变了的必须是 0**，否则脚本以退出码 1 结束。

想只跑某几个包：改下面 `PICKS`（写包名即可）。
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
    sliceseg(lines::AbstractVector{<:AbstractString}, a::Int, b::Int)

Join lines `a`..`b` and widen the range until the text parses on its own
"""
function sliceseg(lines::AbstractVector{<:AbstractString}, a::Int, b::Int)
    seg = join(lines[a:b], "\n")
    while b < length(lines) && b - a < 400 && isnothing(CodeStyle.astof(seg))
        b  += 1
        seg = join(lines[a:b], "\n")
    end
    return (seg = seg, stop = b)
end


"""
    slicestat(files::Vector{String})

Count function slices, named slices, and the slices that still do not parse
"""
function slicestat(files::Vector{String})
    nslice = 0
    nnamed = 0
    nbad   = 0
    for f ∈ files
        src   = CodeStyle.readsrc(f)
        lines = split(read(f, String), '\n')
        for d ∈ CodeStyle.finddefs(src)
            nslice += 1
            isempty(strip(d.name)) && continue
            1 ≤ d.start ≤ d.stop ≤ length(lines) || continue
            nnamed += 1
            isnothing(CodeStyle.astof(sliceseg(lines, d.start, d.stop).seg)) && (nbad += 1)
        end
    end
    return (all = nslice, named = nnamed, bad = nbad)
end


"""
    fnphase(files::Vector{String}, root::String, work::String)

Fix the first few functions of every file and compare the whole-file trees
"""
function fnphase(files::Vector{String}, root::String, work::String)
    bad   = String[]
    nfile = 0
    for (i, f) ∈ enumerate(files)
        text = read(f, String)
        ex1  = CodeStyle.astof(text)
        isnothing(ex1) && continue
        ds = [d for d ∈ CodeStyle.finddefs(CodeStyle.readsrc(f)) if !isempty(strip(d.name))]
        isempty(ds) && continue
        dst = joinpath(work, relpath(f, root))
        mkpath(dirname(dst))
        changed = false
        for d ∈ ds[1:min(5, end)]
            write(dst, text)
            try
                checkfunction(dst, d.name; correct = true, skip = SKIPR, quiet = true)
            catch
                continue
            end
            got = read(dst, String)
            got == text && continue
            changed = true
            CodeStyle.sameast(ex1, CodeStyle.astof(got)) ||
                push!(bad, relpath(f, root) * " :: " * d.name)
            text = got
            ex1  = CodeStyle.astof(text)
            isnothing(ex1) && break
        end
        changed && (nfile += 1)
        i % 100 == 0 && println("  ... 已跑 $i / $(length(files))")
    end
    return (changed = nfile, bad = bad)
end


"""
    main(args::Vector{String})

Run the slice audit and return the process exit code
"""
function main(args::Vector{String})
    root  = isempty(args) ? joinpath(first(DEPOT_PATH), "packages") : args[1]
    limit = length(args) ≥ 2 ? parse(Int, args[2]) : 0
    if !isdir(root)
        println("没找到包根目录：$root")
        println("用法：julia --project=. examples/audit-slices.jl [包根目录] [最多几个文件]")
        return 1
    end
    files = sourcefiles(versiondirs(root, PICKS))
    if isempty(files)
        println("$root 下一个 .jl 都没有")
        return 1
    end
    limit > 0 && (files = files[1:min(limit, end)])
    println("文件 $(length(files)) 个")

    st = slicestat(files)
    println("函数片 $(st.all) 个，有名字的 $(st.named) 个，扩片后仍解析不干净的 $(st.bad) 个")

    work = mktempdir()
    got  = fnphase(files, root, work)
    println("\ncheckfunction 改动了 $(got.changed) 个文件，" *
            "整文件语法树变了的 $(length(got.bad)) 个")
    for b ∈ got.bad
        println("  ✗ ", b)
    end
    isempty(got.bad) && rm(work; recursive = true, force = true)
    return isempty(got.bad) ? 0 : 1
end


exit(main(ARGS))
