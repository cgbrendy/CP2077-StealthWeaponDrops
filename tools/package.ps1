<#
.SYNOPSIS
  Builds the distributable zip: dist\StealthWeaponDrops-<VERSION>.zip

.DESCRIPTION
  Zips the contents of the repo's game\ folder. The zip's root is the game root
  (it starts with r6\...), so users can unzip it straight into "Cyberpunk 2077\",
  and Vortex and MO2 install it without extra configuration.

  The version comes from the VERSION file at the repo root.
  dist\ is git-ignored; a zip with the same name is overwritten.

  Entries are written with forward-slash paths through System.IO.Compression.
  Windows PowerShell's Compress-Archive writes backslashes, which some mod
  managers handle badly.

.PARAMETER Release
  Sets SWD.Config.debug to false in the zipped config.yaml, so players get no
  diagnostic logging. The config.yaml in the repo is not changed.

.EXAMPLE
  .\tools\package.ps1             # test build (debug logging as in the repo)

.EXAMPLE
  .\tools\package.ps1 -Release    # release build (debug logging off)
#>
param(
  [switch]$Release
)
$ErrorActionPreference = 'Stop'
$repo    = Split-Path -Parent $PSScriptRoot
$version = (Get-Content (Join-Path $repo 'VERSION') -Raw).Trim()
$dist    = Join-Path $repo 'dist'
$stage   = Join-Path $dist 'stage'   # temporary copy of game\ that gets zipped
$zip     = Join-Path $dist "StealthWeaponDrops-$version.zip"

# Stage a fresh copy of game\.
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item (Join-Path $repo 'game\*') $stage -Recurse -Force

if ($Release) {
  # Flip only the debug flag's value; keep the rest of the file (and its comments) as is.
  $cfg = Join-Path $stage 'r6\tweaks\StealthWeaponDrops\config.yaml'
  $text = Get-Content $cfg -Raw
  $text = $text -replace '(SWD\.Config\.debug:\s*\r?\n\s*\$type: Bool\s*\r?\n\s*\$value: )true', '${1}false'
  [IO.File]::WriteAllText($cfg, $text)
  Write-Host "release build: debug logging off"
}

# Write the zip with forward-slash entry names.
if (Test-Path $zip) { Remove-Item $zip -Force }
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
