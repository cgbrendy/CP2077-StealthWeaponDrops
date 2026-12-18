<#
.SYNOPSIS
  Copies the mod (everything under .\game) into the Cyberpunk 2077 install.
  Only this mod's own folders are mirrored (stale files in them removed); nothing else is touched.

.EXAMPLE
  .\tools\deploy.ps1
  .\tools\deploy.ps1 -GameDir "D:\GOG Games\Cyberpunk 2077"
#>
param(
  [string]$GameDir = "F:\SteamLibrary\steamapps\common\Cyberpunk 2077"
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src  = Join-Path $repo 'game'

if (-not (Test-Path (Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'))) {
  throw "Cyberpunk2077.exe not found under '$GameDir'. Pass -GameDir."
}

# Mod-owned folders: mirrored exactly (robocopy /MIR) so removed files don't linger.
$owned = @(
  'r6\scripts\StealthWeaponDrops',
  'r6\tweaks\StealthWeaponDrops'
)
foreach ($rel in $owned) {
  $from = Join-Path $src $rel
  $to   = Join-Path $GameDir $rel
  if (-not (Test-Path $from)) { continue }
  robocopy $from $to /MIR /NJH /NJS /NP /NFL /NDL | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "robocopy failed for $rel (exit $LASTEXITCODE)" }
  Write-Host "deployed  $rel"
}

# Dependency sanity check (we never install or overwrite these).
$deps = [ordered]@{
  'RED4ext'   = 'red4ext\RED4ext.dll'
  'redscript' = 'engine\tools\scc.exe'
  'TweakXL'   = 'red4ext\plugins\TweakXL\TweakXL.dll'
  'Codeware'  = 'red4ext\plugins\Codeware\Codeware.dll'
}
foreach ($name in $deps.Keys) {
  $ok = Test-Path (Join-Path $GameDir $deps[$name])
  Write-Host ("{0,-10} {1}" -f $name, $(if ($ok) { 'found' } else { 'MISSING - install it from Nexus (see README)' }))
}
