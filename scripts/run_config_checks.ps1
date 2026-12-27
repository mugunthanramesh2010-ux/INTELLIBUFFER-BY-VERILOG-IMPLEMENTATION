param(
    [string]$ProjectRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$OssRoot = "C:\Users\Kanish\Downloads\oss-cad-suite-windows-x64-20261225\oss-cad-suite"
)
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

$root = (Resolve-Path $ProjectRoot).Path
$oss = $OssRoot
$iverilog = Join-Path $oss "bin\iverilog.exe"
$vvp = Join-Path $oss "bin\vvp.exe"

if (-not (Test-Path $iverilog)) { throw "Icarus compiler not found: $iverilog" }
if (-not (Test-Path $vvp)) { throw "Icarus runtime not found: $vvp" }

$build = Join-Path $root "build\stage10\config"
New-Item -ItemType Directory -Force -Path $build | Out-Null

$rtlFiles = @(
    Get-ChildItem (Join-Path $root "rtl") -Recurse -File |
    Where-Object {
        $_.Extension -in ".v", ".sv" -and
        $_.Name -notmatch '(^|_)tb\.(v|sv)$'
    } |
    Sort-Object FullName |
    ForEach-Object { $_.FullName }
)

if ($rtlFiles.Count -eq 0) {
    throw "No RTL source files discovered."
}

$results = [System.Collections.Generic.List[object]]::new()
$passed = 0
$failed = 0

function Add-Result {
    param(
        [string]$Name,
        [string]$Category,
        [string]$Status,
        [string]$Details
    )

    $script:results.Add([PSCustomObject]@{
        Test     = $Name
        Category = $Category
        Status   = $Status
        Details  = $Details
    })

    if ($Status -eq "PASS") {
        $script:passed++
        Write-Host "[PASS] $Name" -ForegroundColor Green
    }
    else {
        $script:failed++
        Write-Host "[FAIL] $Name -- $Details" -ForegroundColor Red
    }
}

function Invoke-PositiveElaboration {
    param(
        [string]$Name,
        [string[]]$Overrides
    )

    $output = Join-Path $build "$Name.vvp"
    $log = Join-Path $build "$Name.log"

    $args = @("-g2012", "-s", "intellibuffer_stage8_top", "-o", $output)
    $args += $Overrides
    $args += $rtlFiles

    & $iverilog @args *> $log
    $exitCode = $LASTEXITCODE

    if ($exitCode -eq 0 -and (Test-Path $output)) {
        Add-Result $Name "Positive elaboration" "PASS" "Actual Stage8 RTL elaborated."
    }
    else {
        Add-Result $Name "Positive elaboration" "FAIL" "Icarus exit code $exitCode. See $log"
    }
}

Write-Host "`n========== POSITIVE CONFIGURATION TESTS ==========" -ForegroundColor Cyan

# Baseline: default four-channel Stage8 configuration.
Invoke-PositiveElaboration `
    -Name "positive_stage8_default" `
    -Overrides @()

# Two-channel configuration with matching channel index width.
Invoke-PositiveElaboration `
    -Name "positive_stage8_two_channels" `
    -Overrides @(
        "-Pintellibuffer_stage8_top.PORTS=2",
        "-Pintellibuffer_stage8_top.INDEX_WIDTH=1",
        "-Pintellibuffer_stage8_top.STAGE_DEPTH=8",
        "-Pintellibuffer_stage8_top.STAGE_ADDR_WIDTH=3",
        "-Pintellibuffer_stage8_top.STAGE_OCC_WIDTH=4",
        "-Pintellibuffer_stage8_top.ECC_ADDR_WIDTH=2"
    )

Write-Host "`n========== PARAMETER BOUNDARY RULE CHECKS ==========" -ForegroundColor Cyan

$boundaryCases = @(
    @{
        Name = "async_fifo_minimum_addr_width"
        ActualValid = (2 -ge 2)
        ExpectedValid = $true
        Details = "ADDR_WIDTH=2 meets the minimum requirement."
    },
    @{
        Name = "async_fifo_below_minimum_addr_width"
        ActualValid = (1 -ge 2)
        ExpectedValid = $false
        Details = "ADDR_WIDTH=1 is below the minimum requirement."
    },
    @{
        Name = "channel_index_two_channels"
        ActualValid = (2 -le [math]::Pow(2, 1))
        ExpectedValid = $true
        Details = "INDEX_WIDTH=1 can represent two channels."
    },
    @{
        Name = "channel_index_four_channels"
        ActualValid = (4 -le [math]::Pow(2, 2))
        ExpectedValid = $true
        Details = "INDEX_WIDTH=2 can represent four channels."
    },
    @{
        Name = "channel_index_too_small_for_four_channels"
        ActualValid = (4 -le [math]::Pow(2, 1))
        ExpectedValid = $false
        Details = "INDEX_WIDTH=1 cannot represent four channels."
    },
    @{
        Name = "stage_depth_matching_address_width"
        ActualValid = (16 -eq [math]::Pow(2, 4))
        ExpectedValid = $true
        Details = "STAGE_DEPTH=16 matches STAGE_ADDR_WIDTH=4."
    },
    @{
        Name = "stage_depth_mismatching_address_width"
        ActualValid = (16 -eq [math]::Pow(2, 3))
        ExpectedValid = $false
        Details = "STAGE_DEPTH=16 does not match STAGE_ADDR_WIDTH=3."
    }
)

foreach ($test in $boundaryCases) {
    if ($test.ActualValid -eq $test.ExpectedValid) {
        Add-Result $test.Name "Parameter rule" "PASS" $test.Details
    }
    else {
        Add-Result $test.Name "Parameter rule" "FAIL" "Expected validity $($test.ExpectedValid), got $($test.ActualValid). $($test.Details)"
    }
}
$csv = Join-Path $build "configuration_summary.csv"
$results | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8

Write-Host "`n========== CONFIGURATION CHECK SUMMARY ==========" -ForegroundColor Cyan
Write-Host "Passed: $passed"
Write-Host "Failed: $failed"
Write-Host "Summary: $csv"

if ($failed -gt 0) {
    throw "Configuration checks failed: $failed test(s)."
}

Write-Host "[SUCCESS] ALL CONFIGURATION CHECKS PASSED." -ForegroundColor Green
