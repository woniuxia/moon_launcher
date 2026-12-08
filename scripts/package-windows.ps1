<#
.SYNOPSIS
Build the native Windows launcher and stage a portable zip under dist\.

.DESCRIPTION
Runs the same steps the README documents by hand: import the MSVC + zlib
environment, build windows_skia for the native target, copy Skia's icudtl.dat
next to the executable, then stage

    dist\moon-launcher-<version>-windows-x64\
        MoonLauncher.exe
        icudtl.dat
        LICENSE.txt
        THIRD-PARTY-NOTICES.txt
        README.txt
        licenses\            (Skia, ICU, HarfBuzz, libpng, libjpeg-turbo,
                              zlib, Wuffs, SPIRV-Cross, pinyin-data, pypinyin)

and zip that folder. Nothing is signed; SmartScreen will warn on first run.

.PARAMETER Version
Overrides the version taken from moon.mod.

.PARAMETER Configuration
Build profile to package: release (default) or debug.

.PARAMETER SkipBuild
Package whatever is already in _build instead of rebuilding.

.EXAMPLE
.\scripts\package-windows.ps1

.EXAMPLE
.\scripts\package-windows.ps1 -Configuration debug -SkipBuild
#>
[CmdletBinding()]
param(
    [string] $Version = "",
    [ValidateSet("release", "debug")]
    [string] $Configuration = "release",
    [switch] $SkipBuild
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
Push-Location $repo

try {
    if (-not $Version) {
        $mod = Get-Content moon.mod -Raw
        $Version = [regex]::Match($mod, 'version\s*=\s*"([^"]+)"').Groups[1].Value
        if (-not $Version) { throw "cannot read version from moon.mod" }
    }

    if (-not $SkipBuild) {
        # The env script prints its own summary and switches the error
        # preference; native tools write progress to stderr, so keep that from
        # turning into a terminating error and check $LASTEXITCODE instead.
        . .\.mooncakes\wzzc-dev\moui\scripts\windows\msvc_env.ps1 | Out-Null
        $ErrorActionPreference = "Continue"
        $buildArgs = @("build", "windows_skia", "--target", "native")
        if ($Configuration -eq "release") { $buildArgs += "--release" }
        & moon @buildArgs
        if ($LASTEXITCODE -ne 0) { throw "moon build failed with exit code $LASTEXITCODE" }
        & .\scripts\setup-skia-icu.ps1 -Profile $Configuration
        if ($LASTEXITCODE -ne 0) { throw "setup-skia-icu failed with exit code $LASTEXITCODE" }
        $ErrorActionPreference = "Stop"
    }

    $buildDir = "_build\native\$Configuration\build\windows_skia"
    foreach ($file in @("windows_skia.exe", "icudtl.dat")) {
        if (-not (Test-Path (Join-Path $buildDir $file))) {
            throw "missing $file in $buildDir; build first"
        }
    }

    # Everything below is compiled into the exe (Skia and its graphics stack,
    # plus the pinyin table) or shipped next to it (icudtl.dat is ICU's data),
    # so the upstream notices travel with the binary, not only with the sources.
    # Missing one is a distribution defect, so fail before staging anything.
    $noticeFiles = @(
        "licenses\skia\LICENSE",
        "licenses\icu\LICENSE",
        "licenses\harfbuzz\COPYING",
        "licenses\libpng\LICENSE",
        "licenses\libjpeg-turbo\LICENSE.md",
        "licenses\libjpeg-turbo\README.ijg",
        "licenses\zlib\LICENSE",
        "licenses\wuffs\LICENSE",
        "licenses\spirv-cross\LICENSE",
        "licenses\pinyin-data\LICENSE.md",
        "licenses\pypinyin\LICENSE.md"
    )
    foreach ($notice in $noticeFiles) {
        if (-not (Test-Path -LiteralPath $notice)) {
            throw "missing third-party notice $notice; see THIRD_PARTY_NOTICES.md"
        }
    }

    $name = "moon-launcher-$Version-windows-x64"
    $dist = Join-Path $repo "dist"
    $stage = Join-Path $dist $name
    if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
    New-Item -ItemType Directory -Path $stage -Force | Out-Null

    Copy-Item (Join-Path $buildDir "windows_skia.exe") (Join-Path $stage "MoonLauncher.exe")
    Copy-Item (Join-Path $buildDir "icudtl.dat") (Join-Path $stage "icudtl.dat")
    Copy-Item "LICENSE" (Join-Path $stage "LICENSE.txt")
    Copy-Item "THIRD_PARTY_NOTICES.md" (Join-Path $stage "THIRD-PARTY-NOTICES.txt")
    Copy-Item "licenses" (Join-Path $stage "licenses") -Recurse

    # Built as an array instead of a here-string so the file survives LF-only
    # editing, which Windows PowerShell cannot parse here-strings in.
    $readmeLines = @(
        "Moon Launcher $Version - Windows x64 免安装版",
        "================================================",
        "",
        "启动",
        "  双击 MoonLauncher.exe。窗口出现在鼠标所在显示器的正中。",
        "  Alt+Space：全局呼出 / 收起。热键被别的程序占用时，启动会打印提示，",
        "  启动器本身照常可用（只是没有全局热键）。",
        "",
        "使用",
        "  输入即过滤本机程序与系统项（开始菜单快捷方式、App Paths、固定系统项）。",
        "  ↑ / ↓ 移动高亮，Enter 打开并收起窗口，Esc 清空查询。",
        "  点击候选项只选中它、把焦点送回搜索框，不启动，避免误点开出程序。",
        "  查询以 = 开头进入计算模式：=1+2、(1+2)*3、2^10、1.5e3 都是合法算式，",
        "  Enter 复制结果；算式不完整、除数为 0、结果超出范围时只显示原因，不覆盖剪贴板。",
        "",
        "文件",
        "  MoonLauncher.exe  主程序（$Configuration 构建，MSVC 运行时静态链接）",
        "  icudtl.dat        Skia 的 ICU 数据，必须和 exe 在同一目录",
        "  LICENSE.txt       Apache License 2.0",
        "  THIRD-PARTY-NOTICES.txt",
        "                    第三方组件清单，原文在 licenses\ 下，请勿删除",
        "  licenses\         Skia（BSD-3）、ICU（Unicode License V3）、HarfBuzz、libpng、",
        "                    libjpeg-turbo、zlib、Wuffs、SPIRV-Cross 与拼音数据的许可原文",
        "",
        "要求",
        "  Windows 10 / 11 x64，显卡驱动支持 D3D12。",
        "  未经代码签名：首次运行 SmartScreen 可能提示「未知发布者」。",
        "",
        "已知限制",
        "  本机程序目录只在启动时读一次，新安装的程序要重开启动器才会出现。"
    )
    $readme = ($readmeLines -join "`r`n") + "`r`n"
    $readmePath = Join-Path (Resolve-Path $stage) "README.txt"
    [System.IO.File]::WriteAllText(
        $readmePath,
        $readme,
        (New-Object System.Text.UTF8Encoding($true))
    )

    $zip = Join-Path $dist "$name.zip"
    if (Test-Path $zip) { Remove-Item $zip -Force }
    Compress-Archive -Path $stage -DestinationPath $zip -CompressionLevel Optimal

    Write-Output "packaged  $zip"
    Get-ChildItem $stage | Select-Object Name, Length | Format-Table -AutoSize
    Write-Output ("sha256    " + (Get-FileHash $zip -Algorithm SHA256).Hash)
}
finally {
    Pop-Location
}
