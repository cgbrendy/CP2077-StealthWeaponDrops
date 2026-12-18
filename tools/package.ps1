<#
.SYNOPSIS
  Builds dist\StealthWeaponDrops-<version>.zip. The zip root is the game root
  (r6\...), so it can be unzipped straight into "Cyberpunk 2077\" or installed
  with Vortex / MO2.

.EXAMPLE
  .\tools\package.ps1            # version from .\VERSION
  .\tools\package.ps1 -Release   # also sets SWD.Config.debug to false inside the zip
#>
param(
  [switch]$Release
)
$ErrorActionPreference = 'Stop'
$repo    = Split-Path -Parent $PSScriptRoot
$version = (Get-Content (Join-Path $repo 'VERSION') -Raw).Trim()
$dist    = Join-Path $repo 'dist'
$stage   = Join-Path $dist 'stage'
$zip     = Join-Path $dist "StealthWeaponDrops-$version.zip"

if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item (Join-Path $repo 'game\*') $stage -Recurse -Force

if ($Release) {
  $cfg = Join-Path $stage 'r6\tweaks\StealthWeaponDrops\config.yaml'
  $text = Get-Content $cfg -Raw
  $text = $text -replace '(SWD\.Config\.debug:\s*\r?\n\s*\$type: Bool\s*\r?\n\s*\$value: )true', '${1}false'
  [IO.File]::WriteAllText($cfg, $text)
  Write-Host "release build: debug logging off"
}

if (Test-Path $zip) { Remove-Item $zip -Force }
# Build the zip with forward-slash entry names (Windows PowerShell's Compress-Archive
# writes backslashes, which some mod managers mis-handle).
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::Open($zip, 'Create')
try {
  Get-ChildItem $stage -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($stage.Length + 1).Replace('\', '/')
    [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $_.FullName, $rel) | Out-Null
  }
} finally {
  $archive.Dispose()
}
Remove-Item $stage -Recurse -Force
Write-Host "packaged $zip"
