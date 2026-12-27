param(
    [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$OssRoot = "C:\Users\Kanish\Downloads\oss-cad-suite-windows-x64-20261225\oss-cad-suite"
)

$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

$root = (Resolve-Path $ProjectRoot).Path
$iverilog = Join-Path $OssRoot "bin\iverilog.exe"
$vvp = Join-Path $OssRoot "bin\vvp.exe"

if (!(Test-Path $iverilog) -or !(Test-Path $vvp)) {
    throw "Icarus Verilog or VVP executable is missing."
}

Push-Location $root
try {
    $build = Join-Path $root "build\stage10\regression"
    New-Item -ItemType Directory -Force -Path $build | Out-Null

    $rtlFiles = @(
        Get-ChildItem .\rtl -Recurse -File |
        Where-Object {
            $_.Extension -in ".v", ".sv" -and
            $_.Name -notmatch '(^|_)tb\.(v|sv)$'
        } |
        Sort-Object FullName
    )

    $tbFiles = @(
        Get-ChildItem .\tb -Recurse -File |
        Where-Object { $_.Extension -in ".v", ".sv" } |
        Sort-Object FullName
    )

    if ($rtlFiles.Count -ne 32) {
        Write-Warning "Expected 32 RTL files based on the current inventory; found $($rtlFiles.Count). Review the source list."
    }

    if ($tbFiles.Count -ne 22) {
        Write-Warning "Expected 22 testbench files based on the current inventory; found $($tbFiles.Count). Review the testbench list."
    }

    $rtlPaths = @($rtlFiles | ForEach-Object { $_.FullName })
    $results = @()
    $failureCount = 0

    foreach ($tb in $tbFiles) {
        $content = Get-Content $tb.FullName -Raw
        $moduleMatches = [regex]::Matches(
            $content,
            '(?m)^\s*module\s+([A-Za-z_][A-Za-z0-9_]*)'
        )

        if ($moduleMatches.Count -ne 1) {
            Write-Warning "Skipping $($tb.FullName): expected one module declaration, found $($moduleMatches.Count)."
            continue
        }

        $top = $moduleMatches[0].Groups[1].Value
        $safeName = [regex]::Replace($top, '[^A-Za-z0-9_.-]', '_')
        $simFile = Join-Path $build "$safeName.vvp"
        $compileLog = Join-Path $build "$safeName.compile.log"

        Write-Host "`n[COMPILE] $top" -ForegroundColor Cyan

        $compileArgs = @("-g2012", "-s", $top, "-o", $simFile) + $rtlPaths + @($tb.FullName)
        & $iverilog @compileArgs *> $compileLog
        $compileExit = $LASTEXITCODE

        if ($compileExit -ne 0 -or !(Test-Path $simFile)) {
            Write-Host "[FAIL] Compilation: $top (exit $compileExit)" -ForegroundColor Red
            $results += [PSCustomObject]@{ Test=$top; Seed=""; Status="COMPILE_FAIL"; ExitCode=$compileExit }
            $failureCount++
            continue
        }

        $seeds = @("")
        if ($top -eq "intellibuffer_stage9_stress_tb") {
            $seeds = @("1", "12345", "20261227")
        }

        foreach ($seed in $seeds) {
            $suffix = if ($seed -eq "") { "default" } else { "seed_$seed" }
            $runLog = Join-Path $build "$safeName.$suffix.log"

            Write-Host "[SIMULATE] $top $suffix" -ForegroundColor Yellow

            if ($top -eq "intellibuffer_stage9_stress_tb") {
                & $vvp $simFile "+SEED=$seed" "+RRSEED=$seed" *> $runLog
            }
            else {
                & $vvp $simFile *> $runLog
            }

            $runExit = $LASTEXITCODE
            $runText = if (Test-Path $runLog) { Get-Content $runLog -Raw } else { "" }

            $reportedFailure = $runText -match '(?im)\[FAIL\]|Failed checks\s*:\s*[1-9][0-9]*'
            $success = ($runExit -eq 0) -and (-not $reportedFailure)

            if ($success) {
                Write-Host "[PASS] $top $suffix" -ForegroundColor Green
                $results += [PSCustomObject]@{ Test=$top; Seed=$suffix; Status="PASS"; ExitCode=$runExit }
            }
            else {
                Write-Host "[FAIL] $top $suffix (exit $runExit; inspect $runLog)" -ForegroundColor Red
                $results += [PSCustomObject]@{ Test=$top; Seed=$suffix; Status="SIM_FAIL"; ExitCode=$runExit }
                $failureCount++
            }
        }
    }

    $summary = Join-Path $build "regression_summary.csv"
    $results | Export-Csv -NoTypeInformation -Encoding UTF8 -Path $summary

    $passed = @($results | Where-Object { $_.Status -eq "PASS" }).Count

    Write-Host "`n========== REGRESSION SUMMARY ==========" -ForegroundColor Cyan
    $results | Format-Table -AutoSize
    Write-Host "Passed runs : $passed"
    Write-Host "Failed runs : $failureCount"
    Write-Host "Summary CSV : $summary"

    if ($failureCount -gt 0) {
        throw "Regression failed. Inspect individual logs in $build."
    }

    Write-Host "[SUCCESS] ALL DISCOVERED TESTBENCH RUNS PASSED." -ForegroundColor Green
}
finally {
    Pop-Location
}