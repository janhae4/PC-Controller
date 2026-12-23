param(
    [string]$Version = "2.0.0",
    [switch]$SkipInstaller
)

$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent $PSScriptRoot
$PublishDir = Join-Path $RootDir "publish\app"
$ReleaseDir = Join-Path $RootDir "release"

Write-Host "==> Cleaning previous publish output..." -ForegroundColor Cyan
if (Test-Path $PublishDir) { Remove-Item -Recurse -Force $PublishDir }
New-Item -ItemType Directory -Force -Path $PublishDir | Out-Null
New-Item -ItemType Directory -Force -Path $ReleaseDir | Out-Null

Write-Host "==> Publishing PCController.Agent (self-contained win-x64, v$Version)..." -ForegroundColor Cyan
dotnet publish (Join-Path $RootDir "PcController.Agent\PcController.Agent.csproj") `
    -c Release -r win-x64 --self-contained true `
    -p:Version=$Version -p:AssemblyVersion="$Version.0" -p:FileVersion="$Version.0" `
    -p:DebugType=None -p:DebugSymbols=false `
    -o $PublishDir
if ($LASTEXITCODE -ne 0) { throw "Failed to publish PCController.Agent" }

Write-Host "==> Publishing PCController UI (self-contained win-x64, v$Version)..." -ForegroundColor Cyan
dotnet publish (Join-Path $RootDir "PCController.csproj") `
    -c Release -r win-x64 --self-contained true `
    -p:Version=$Version -p:AssemblyVersion="$Version.0" -p:FileVersion="$Version.0" `
    -p:DebugType=None -p:DebugSymbols=false `
    -o $PublishDir
if ($LASTEXITCODE -ne 0) { throw "Failed to publish PCController" }

# Remove dev/debug artifacts and unused WinAppSDK MUI locale folders (keep en-us, vi-VN)
Get-ChildItem -Path $PublishDir -Filter "*.pdb" -ErrorAction SilentlyContinue | Remove-Item -Force
Remove-Item (Join-Path $PublishDir "createdump.exe") -Force -ErrorAction SilentlyContinue
$KeepLocales = @("en-us", "vi-VN")
Get-ChildItem -Path $PublishDir -Directory | Where-Object {
    ($KeepLocales -notcontains $_.Name) -and (Test-Path (Join-Path $_.FullName "*.mui"))
} | Remove-Item -Recurse -Force

Write-Host "==> Running production self-test on PCController.Agent.exe..." -ForegroundColor Cyan
& (Join-Path $PublishDir "PCController.Agent.exe") --self-test
if ($LASTEXITCODE -ne 0) { throw "Production self-test failed!" }

if (-not $SkipInstaller) {
    $IsccCandidates = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe",
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
    )
    $Iscc = $IsccCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $Iscc) {
        $cmd = Get-Command iscc -ErrorAction SilentlyContinue
        if ($cmd) { $Iscc = $cmd.Source }
    }
    if (-not $Iscc) {
        throw "Inno Setup 6 (ISCC.exe) not found. Install via: winget install JRSoftware.InnoSetup"
    }

    Write-Host "==> Compiling Windows Setup Installer via Inno Setup 6..." -ForegroundColor Cyan
    & $Iscc "/DMyAppVersion=$Version" (Join-Path $RootDir "installer\PCController.iss")
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup compilation failed!" }

    $SetupExe = Join-Path $ReleaseDir "PC-Controller-Setup-$Version.exe"
    $SizeMB = [math]::Round((Get-Item $SetupExe).Length / 1MB, 2)
    Write-Host "==> SUCCESS! Setup installer ready: $SetupExe ($SizeMB MB)" -ForegroundColor Green
}
