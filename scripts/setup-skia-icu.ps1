<#
.SYNOPSIS
Copy Skia's ICU data file (icudtl.dat) next to the native Skia executables.

.DESCRIPTION
moui_skia links Skia's static ICU build (SK_USING_THIRD_PARTY_ICU). At startup
Skia calls SkLoadICU(), which memory-maps "<exe dir>\icudtl.dat" and hands the
bytes to udata_setCommonData(). When that file is absent, Skia prints:

    SkLoadICU: datafile '<exe dir>\icudtl.dat' is missing.

and ICU-backed Unicode features (line breaking, bidi, grapheme clusters) fall
back to the reduced implementation.

Skia only ever looks next to the module, and the data file ships inside the
Skia package that moui_skia unpacks into the (gitignored) .skia-cache, so each
executable needs its own copy. `moon build` has no post-link copy hook, so run
this script after building (and again after `moon clean` or after the Skia
package is re-fetched).

.PARAMETER Package
Executable package to patch. Defaults to windows_skia.

.PARAMETER Profile
Build profiles to patch. Missing profiles are skipped, not created.

.EXAMPLE
.\scripts\setup-skia-icu.ps1

.EXAMPLE
.\scripts\setup-skia-icu.ps1 -Profile release
#>
[CmdletBinding()]
param(
    [string] $Package = "windows_skia",
    [string[]] $Profile = @("debug", "release")
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$cacheRoot = Join-Path $repoRoot ".mooncakes\wzzc-dev\moui_skia\.skia-cache"

if (-not (Test-Path -LiteralPath $cacheRoot)) {
    throw "Skia package cache not found: $cacheRoot`nBuild the native entry first: moon build $Package --target native"
}

# -ErrorAction SilentlyContinue: the unpacked Skia tree has paths beyond
# MAX_PATH, which older Get-ChildItem versions refuse to descend into.
$dataFile = Get-ChildItem -LiteralPath $cacheRoot -Recurse -Filter "icudtl.dat" -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTimeUtc -Descending |
    Select-Object -First 1

if (-not $dataFile) {
    throw "icudtl.dat not found under $cacheRoot`nRe-fetch the Skia package: moon build $Package --target native"
}
Write-Host "source $($dataFile.FullName)"

$targets = @()
foreach ($name in $Profile) {
    $dir = Join-Path $repoRoot "_build\native\$name\build\$Package"
    if (Test-Path -LiteralPath $dir) {
        $targets += $dir
    }
}

if ($targets.Count -eq 0) {
    throw "No build output for '$Package' (expected _build\native\<profile>\build\$Package)`nBuild it first: moon build $Package --target native"
}

foreach ($dir in $targets) {
    $dest = Join-Path $dir "icudtl.dat"
    $current = Get-Item -LiteralPath $dest -ErrorAction SilentlyContinue
    if ($current -and $current.Length -eq $dataFile.Length) {
        Write-Host "ok     $dest"
        continue
    }
    Copy-Item -LiteralPath $dataFile.FullName -Destination $dest -Force
    Write-Host "copy   $dest"
}
