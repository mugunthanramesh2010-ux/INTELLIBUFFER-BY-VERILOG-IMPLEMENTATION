param(
    [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$OssRoot = "C:\Users\Kanish\Downloads\oss-cad-suite-windows-x64-20261225\oss-cad-suite"
)

$ErrorActionPreference = "Stop"

$root = (Resolve-Path $ProjectRoot).Path

Write-Host "`n==========================================" -ForegroundColor Cyan
Write-Host " INTELLIBUFFER STAGE 10 MASTER VALIDATION"
Write-Host "==========================================" -ForegroundColor Cyan

$steps = @(
    "run_regression.ps1",
    "run_lint.ps1",
    "run_yosys.ps1",
    "run_config_checks.ps1"
)

foreach ($step in $steps) {
    $scriptPath = Join-Path $PSScriptRoot $step

    if (-not (Test-Path $scriptPath)) {
        throw "Required validation script missing: $scriptPath"
    }

    Write-Host "`n[STAGE 10] Running $step" -ForegroundColor Yellow

    & $scriptPath -ProjectRoot $root -OssRoot $OssRoot

    Write-Host "[PASS] Completed $step" -ForegroundColor Green
}

Write-Host "`n[SUCCESS] Stage 10 automated validation completed." -ForegroundColor Green
Write-Host "Regression, lint, Yosys and configuration checks completed."
Write-Host "Release packaging remains a separate gate."
