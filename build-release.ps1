<#
  Builds the release zips that are attached to a GitHub release:
    dist\BarutAliWelcomePage-<version>.zip   versioned name (archive, release notes)
    dist\BarutAliWelcomePage.zip             same content, stable name
  Attach BOTH to the release. The stable name keeps this URL valid for every
  new release, so it can be given to GetIt once:
    https://github.com/kodamelesi/BarutAliWelcomePage/releases/latest/download/BarutAliWelcomePage.zip
  The version is read from FileVersion in BarutAliWelcomePage.dproj.
  The zip contains the package sources only (no build output); GetIt / the
  user compiles and installs BarutAliWelcomePage.dpk.

  Usage:  powershell -ExecutionPolicy Bypass -File build-release.ps1 [-Verify]
    -Verify  also compiles the extracted zip with MSBuild in a temp folder.
#>
param([switch]$Verify)
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot

[xml]$proj = Get-Content (Join-Path $Root 'BarutAliWelcomePage.dproj') -Raw
$keys = ($proj.Project.PropertyGroup | Where-Object { $_.VerInfo_Keys } | Select-Object -First 1).VerInfo_Keys
if ($keys -notmatch 'FileVersion=(\d+)\.(\d+)\.(\d+)') { throw 'FileVersion not found in BarutAliWelcomePage.dproj' }
$Version = "$($Matches[1]).$($Matches[2]).$($Matches[3])"

$Files = @(
    'BarutAliWelcomePage.dpk', 'BarutAliWelcomePage.dproj', 'BarutAliWelcomePage.res',
    'BarutAliWP.Assets.pas', 'BarutAliWP.Config.pas', 'BarutAliWP.Git.pas', 'BarutAliWP.GitDraw.pas',
    'BarutAliWP.Icons.pas', 'BarutAliWP.Lang.pas', 'BarutAliWP.Plugins.pas', 'BarutAliWP.Recent.pas',
    'BarutAliWP.Register.pas', 'BarutAliWP.Watcher.pas',
    'Assets\AddButton.png', 'Assets\GetItIcon.png',
    'README.md', 'README.tr.md', 'LICENSE'
)
foreach ($f in $Files) {
    if (-not (Test-Path (Join-Path $Root $f))) { throw "Missing file: $f" }
}

$Name = "BarutAliWelcomePage-$Version"
$Dist = Join-Path $Root 'dist'
New-Item -ItemType Directory -Force $Dist | Out-Null
$Zip = Join-Path $Dist "$Name.zip"
if (Test-Path $Zip) { Remove-Item -Force $Zip }

# Compress-Archive (Windows PowerShell 5.1) writes '\' in entry names, which
# breaks the zip on other tools; entries are written with '/' instead.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::Open($Zip, 'Create')
try {
    foreach ($f in $Files) {
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $archive, (Join-Path $Root $f), $f.Replace('\', '/'), 'Optimal') | Out-Null
    }
} finally {
    $archive.Dispose()
}
Write-Output "Created $Zip"

# Same zip under a version-independent name for the releases/latest/download URL.
$StableZip = Join-Path $Dist 'BarutAliWelcomePage.zip'
Copy-Item $Zip $StableZip -Force
Write-Output "Created $StableZip"

if ($Verify) {
    $Bds = Join-Path ${env:ProgramFiles(x86)} 'Embarcadero\Studio\37.0'
    $Tmp = Join-Path $env:TEMP "$Name-verify"
    if (Test-Path $Tmp) { Remove-Item -Recurse -Force $Tmp }
    Expand-Archive $Zip $Tmp
    $Out = Join-Path $Tmp 'out'
    New-Item -ItemType Directory -Force $Out | Out-Null
    $cmd = "call `"$Bds\bin\rsvars.bat`" && msbuild `"$Tmp\BarutAliWelcomePage.dproj`" /t:Build /p:Config=Release /p:Platform=Win32 /p:DCC_BplOutput=`"$Out`" /p:DCC_DcpOutput=`"$Out`" /p:DCC_DcuOutput=`"$Out`" /v:minimal /nologo"
    cmd /c $cmd
    if ($LASTEXITCODE -ne 0) { throw "MSBuild failed ($LASTEXITCODE)" }
    if (-not (Test-Path (Join-Path $Out 'BarutAliWelcomePage.bpl'))) { throw 'BarutAliWelcomePage.bpl was not produced' }
    Write-Output "Verified: zip compiles to $Out\BarutAliWelcomePage.bpl"
    Remove-Item -Recurse -Force $Tmp
}
