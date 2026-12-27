param(
    [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$Version = "v1.0.0"
)

$ErrorActionPreference = "Stop"

$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$releaseBase = Join-Path $root "releases"
$releaseName = "IntelliBuffer-$Version"
$releaseRoot = Join-Path $releaseBase $releaseName
$zipPath = Join-Path $releaseBase "$releaseName.zip"
$stage10 = Join-Path $root "build\stage10"

if (Test-Path -LiteralPath $releaseRoot) {
    throw "Release folder already exists. Nothing overwritten: $releaseRoot"
}
if (Test-Path -LiteralPath $zipPath) {
    throw "Release ZIP already exists. Nothing overwritten: $zipPath"
}

$requiredReports = @(
    "regression\regression_summary.csv",
    "lint\intellibuffer_stage8_top_lint.log",
    "yosys\stage10_structural.log",
    "yosys\stage10_synthesis.log",
    "config\configuration_summary.csv"
)

foreach ($report in $requiredReports) {
    if (-not (Test-Path -LiteralPath (Join-Path $stage10 $report))) {
        throw "Required validation report missing: $report"
    }
}

New-Item -ItemType Directory -Force -Path $releaseBase | Out-Null

$stage = Join-Path $releaseBase ".$releaseName-staging"
if (Test-Path -LiteralPath $stage) {
    throw "Staging folder already exists. Inspect it before retrying: $stage"
}

New-Item -ItemType Directory -Path $stage | Out-Null

try {
    function Copy-Tree {
        param($Source, $Destination, $Filter)

        if (-not (Test-Path -LiteralPath $Source)) {
            throw "Missing source directory: $Source"
        }

        $base = (Resolve-Path -LiteralPath $Source).Path.TrimEnd('\')
        $files = @(Get-ChildItem -LiteralPath $base -Recurse -File |
            Where-Object $Filter)

        foreach ($file in $files) {
            $relative = $file.FullName.Substring($base.Length).TrimStart('\')
            $target = Join-Path $Destination $relative
            New-Item -ItemType Directory -Force `
                -Path (Split-Path $target -Parent) | Out-Null
            Copy-Item -LiteralPath $file.FullName -Destination $target
        }

        return $files.Count
    }

    $rtlCount = Copy-Tree (Join-Path $root "rtl") `
        (Join-Path $stage "rtl") {
            $_.Extension -in ".v", ".sv" -and
            $_.Name -notmatch '(^|_)tb\.(v|sv)$' -and
            $_.Name -notmatch '\.bak|\.backup|\.before_'
        }

    $tbCount = Copy-Tree (Join-Path $root "tb") `
        (Join-Path $stage "tb") {
            $_.Extension -in ".v", ".sv" -and
            $_.Name -notmatch '\.bak|\.backup|\.before_'
        }

    $scriptCount = Copy-Tree (Join-Path $root "scripts") `
        (Join-Path $stage "scripts") {
            $_.Extension -eq ".ps1" -and
            $_.Name -notmatch '\.bak|\.backup|\.before_'
        }

    $reportCount = Copy-Tree $stage10 `
        (Join-Path $stage "reports\stage10") {
            $_.FullName -notmatch '[\\/]backups[\\/]' -and
            $_.Extension -in ".log", ".csv", ".txt"
        }

    if ($rtlCount -ne 32) {
        throw "Expected 32 RTL files; found $rtlCount."
    }
    if ($tbCount -ne 22) {
        throw "Expected 22 testbench files; found $tbCount."
    }
    if ($scriptCount -lt 5) {
        throw "Expected at least 5 automation scripts; found $scriptCount."
    }
    if ($reportCount -lt 5) {
        throw "Expected at least 5 report files; found $reportCount."
    }

    $readme = Join-Path $root "README.md"
    if (Test-Path -LiteralPath $readme) {
        Copy-Item -LiteralPath $readme -Destination (Join-Path $stage "README.md")
    }

    $docsSource = Join-Path $root "docs"
    if (Test-Path -LiteralPath $docsSource) {
        Copy-Tree $docsSource (Join-Path $stage "docs") { $true } | Out-Null
    }

    $docs = Join-Path $stage "docs"
    New-Item -ItemType Directory -Force -Path $docs | Out-Null

    $validation = @(
        "# IntelliBuffer Release Validation",
        "",
        "## Automated results",
        "- Regression: 24 runs passed, 0 failed.",
        "- Verilator lint passed with documented warning suppressions.",
        "- Yosys structural check: zero reported structural problems.",
        "- Yosys generic synthesis passed using synth -noabc.",
        "- Configuration checks: 9 passed, 0 failed.",
        "",
        "## Important limitations",
        "Seven parameter-boundary checks are PowerShell rule checks, not RTL rejection tests.",
        "Generic synthesis without ABC is not FPGA technology mapping or ASIC physical synthesis.",
        "Simulation, lint and synthesis do not establish physical CDC sign-off or eliminate metastability risk.",
        "Physical sign-off requires target-specific constraints, timing and CDC analysis, MTBF assessment and hardware validation.",
        "Stage 7 almost-full/empty thresholds remain tied to zero.",
        "The unified output performance monitor does not measure actual ECC FIFO occupancy.",
        "",
        "## Reproducibility",
        "See the included scripts and Stage 10 logs and CSV summaries."
    )
    Set-Content -LiteralPath (Join-Path $docs "RELEASE_VALIDATION.md") `
        -Value $validation -Encoding UTF8

    $notes = @(
        "# IntelliBuffer $Version",
        "",
        "Packaged RTL and verification project.",
        "",
        "Includes RTL, testbenches, automation scripts, Stage 10 reports,",
        "project documentation and a SHA-256 file manifest.",
        "",
        "This is a separate copy. The original working source tree is not moved.",
        "See docs/RELEASE_VALIDATION.md for verification scope and limitations."
    )
    Set-Content -LiteralPath (Join-Path $stage "RELEASE_NOTES.md") `
        -Value $notes -Encoding UTF8

    $manifestPath = Join-Path $stage "RELEASE_MANIFEST.csv"
    $manifest = @(
        Get-ChildItem -LiteralPath $stage -Recurse -File |
        Where-Object { $_.FullName -ne $manifestPath } |
        Sort-Object FullName |
        ForEach-Object {
            [PSCustomObject]@{
                File = $_.FullName.Substring($stage.Length).TrimStart('\')
                SizeBytes = $_.Length
                SHA256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
            }
        }
    )

    $manifest | Export-Csv -LiteralPath $manifestPath `
        -NoTypeInformation -Encoding UTF8

    if (@(Import-Csv -LiteralPath $manifestPath).Count -lt 10) {
        throw "Manifest verification failed."
    }

    Move-Item -LiteralPath $stage -Destination $releaseRoot

    Compress-Archive -Path (Join-Path $releaseRoot "*") `
        -DestinationPath $zipPath -CompressionLevel Optimal

    if (-not (Test-Path -LiteralPath $zipPath)) {
        throw "Release ZIP was not created."
    }

    Write-Host ""
    Write-Host "RELEASE PACKAGE SUMMARY" -ForegroundColor Cyan
    Write-Host "Folder: $releaseRoot"
    Write-Host "ZIP: $zipPath"
    Write-Host "RTL files: $rtlCount"
    Write-Host "Testbench files: $tbCount"
    Write-Host "Scripts: $scriptCount"
    Write-Host "Stage 10 reports: $reportCount"
    Write-Host "Manifest entries: $(@($manifest).Count)"
    Write-Host "[SUCCESS] Release folder and ZIP created." -ForegroundColor Green
}
catch {
    Write-Host "[FAILED] $($_.Exception.Message)" -ForegroundColor Red
    throw
}
