param(
    [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$OssRoot = "C:\Users\Kanish\Downloads\oss-cad-suite-windows-x64-20261225\oss-cad-suite"
)

$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

$root = (Resolve-Path $ProjectRoot).Path
$verilator = Join-Path $OssRoot "bin\verilator_bin.exe"

if (!(Test-Path $verilator)) {
    throw "Verilator executable not found: $verilator"
}

Push-Location $root
try {
    $outDir = Join-Path $root "build\stage10\lint"
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null

    $rtlFiles = @(
        Get-ChildItem .\rtl -Recurse -File |
        Where-Object {
            $_.Extension -in ".v", ".sv" -and
            $_.Name -notmatch '(^|_)tb\.(v|sv)$'
        } |
        Sort-Object FullName
    )

    $rtlPaths = @($rtlFiles | ForEach-Object { $_.FullName })
    $log = Join-Path $outDir "intellibuffer_stage8_top_lint.log"

    $args = @(
        "--lint-only",
        "--top-module", "intellibuffer_stage8_top",
        "-Wall",
        "-Wno-VARHIDDEN",
        "-Wno-WIDTHEXPAND",
        "-Wno-UNUSEDSIGNAL"
    ) + $rtlPaths

    Write-Host "[LINT] intellibuffer_stage8_top"
    & $verilator @args *> $log
    $exit = $LASTEXITCODE

    if ($exit -ne 0) {
        Get-Content $log
        throw "Verilator lint failed with exit code $exit. Log: $log"
    }

    Write-Host "[PASS] Verilator lint completed with the documented warning suppressions." -ForegroundColor Green
    Write-Host "Log: $log"
}
finally {
    Pop-Location
}