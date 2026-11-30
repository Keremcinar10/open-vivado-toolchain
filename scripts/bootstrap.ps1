# bootstrap.ps1 - Windows wrapper: checks CMake >= 3.25, then runs cmake/scripts/bootstrap.cmake.
# Usage: powershell -ExecutionPolicy Bypass -File scripts\bootstrap.ps1 [-Bundles "ninja;oss-cad-suite"]
#                                            [-ToolchainDir <dir>] [-ArchiveDir <dir>] [-Force]
# Compatible with Windows PowerShell 5.1 and PowerShell 7.
param(
    [string]$Bundles = "",
    [string]$ToolchainDir = "",
    [string]$ArchiveDir = "",
    [switch]$Force
)
$ErrorActionPreference = "Stop"

$cmake = Get-Command cmake -ErrorAction SilentlyContinue
if ($null -eq $cmake) {
    Write-Host "CMake was not found on PATH. Install CMake 3.25 or newer, e.g.:" -ForegroundColor Red
    Write-Host "  winget install Kitware.CMake    (then open a new terminal)"
    Write-Host "  or download it from https://cmake.org/download/"
    exit 1
}

$versionLine = (& cmake --version | Select-Object -First 1)
if ($versionLine -match '(\d+)\.(\d+)') {
    $major = [int]$Matches[1]
    $minor = [int]$Matches[2]
    if (($major -lt 3) -or (($major -eq 3) -and ($minor -lt 25))) {
        Write-Host "Found $versionLine but 3.25 or newer is required." -ForegroundColor Red
        exit 1
    }
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$cmArgs = @()
if ($Bundles -ne "")      { $cmArgs += "-DFPGA_BUNDLES=$Bundles" }
if ($ToolchainDir -ne "") { $cmArgs += "-DFPGA_TOOLCHAIN_DIR=$ToolchainDir" }
if ($ArchiveDir -ne "")   { $cmArgs += "-DFPGA_TOOLCHAIN_ARCHIVE_DIR=$ArchiveDir" }
if ($Force)               { $cmArgs += "-DFPGA_FORCE=ON" }
$cmArgs += "-P"
$cmArgs += (Join-Path $repoRoot "cmake\scripts\bootstrap.cmake")

& cmake @cmArgs
exit $LASTEXITCODE
