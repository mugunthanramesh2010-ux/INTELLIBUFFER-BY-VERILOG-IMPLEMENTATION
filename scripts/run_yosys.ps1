param(
    [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$OssRoot = "C:\Users\Kanish\Downloads\oss-cad-suite-windows-x64-20261225\oss-cad-suite"
)

$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

$root = (Resolve-Path $ProjectRoot).Path
$yosys = Join-Path $OssRoot "bin\yosys.exe"

if (!(Test-Path $yosys)) {
    throw "Yosys executable not found: $yosys"
}

Push-Location $root
try {
    $outDir = Join-Path $root "build\stage10\yosys"
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null

    $rtlFiles = @(
        Get-ChildItem .\rtl -Recurse -File |
        Where-Object {
            $_.Extension -in ".v", ".sv" -and
            $_.Name -notmatch '(^|_)tb\.(v|sv)$'
        } |
        Sort-Object FullName
    )

    $readLines = @()
    foreach ($file in $rtlFiles) {
        $relative = $file.FullName.Replace("\", "/")
        $readLines += "read_verilog -sv `"$relative`""
    }

    $structScript = @(
        $readLines
        "hierarchy -check -top intellibuffer_stage8_top"
        "proc"
        "flatten"
        "opt"
        "check -assert"
        "stat"
    )

    $synthScript = @(
        $readLines
        "hierarchy -check -top intellibuffer_stage8_top"
        "synth -noabc -top intellibuffer_stage8_top"
        "check -assert"
        "stat"
    )

    $structPath = Join-Path $outDir "stage10_structural.ys"
    $synthPath = Join-Path $outDir "stage10_synthesis.ys"
    $structLog = Join-Path $outDir "stage10_structural.log"
    $synthLog = Join-Path $outDir "stage10_synthesis.log"

    [System.IO.File]::WriteAllLines($structPath, $structScript, [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllLines($synthPath, $synthScript, [System.Text.UTF8Encoding]::new($false))

    Write-Host "[YOSYS] Structural hierarchy and check"
    & $yosys -s $structPath *> $structLog
    $structExit = $LASTEXITCODE

    if ($structExit -ne 0 -or (Select-String -Path $structLog -Pattern 'Found and reported [1-9][0-9]* problems' -Quiet)) {
        Get-Content $structLog
        throw "Yosys structural check failed. Log: $structLog"
    }

    Write-Host "[PASS] Yosys structural check." -ForegroundColor Green

    Write-Host "[YOSYS] Generic synthesis"
    & $yosys -s $synthPath *> $synthLog
    $synthExit = $LASTEXITCODE

    if ($synthExit -ne 0 -or (Select-String -Path $synthLog -Pattern 'Found and reported [1-9][0-9]* problems' -Quiet)) {
        Get-Content $synthLog
        throw "Yosys synthesis/check failed. Log: $synthLog"
    }

    Write-Host "[PASS] Yosys generic synthesis and structural check." -ForegroundColor Green
    Write-Host "Structural log: $structLog"
    Write-Host "Synthesis log : $synthLog"
}
finally {
    Pop-Location
}