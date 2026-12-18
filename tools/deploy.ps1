<#
.SYNOPSIS
  Installs the mod into a Cyberpunk 2077 install for testing.

.DESCRIPTION
  Copies the repo's game\ folder, which mirrors the game root, into the install.
  Only the mod's own folders are written:

    r6\scripts\StealthWeaponDrops   redscript sources (the game compiles them at launch)
    r6\tweaks\StealthWeaponDrops    TweakXL config.yaml

  Each folder is mirrored with robocopy /MIR, so files deleted from the repo are
  also removed from the install. Nothing else in the game folder is touched.

  Afterwards it reports whether each dependency (RED4ext, redscript, TweakXL,
  Codeware) is installed. It never installs or overwrites them.

  It doesn't compile anything. Run tools\check.ps1 first to catch compile errors
  without launching the game.

.PARAMETER GameDir
  Root of the Cyberpunk 2077 install (the folder that contains bin\ and r6\).
  Default: F:\SteamLibrary\steamapps\common\Cyberpunk 2077

.EXAMPLE
  .\tools\deploy.ps1

.EXAMPLE
  .\tools\deploy.ps1 -GameDir "D:\GOG Games\Cyberpunk 2077"

.NOTES
  To uninstall, delete the two StealthWeaponDrops folders listed above.
  robocopy exit codes 0-7 are success; 8 and above are failures and stop the script.
#>
param(
  [string]$GameDir = "F:\SteamLibrary\steamapps\common\Cyberpunk 2077"
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot   # tools\ -> repo root
$src  = Join-Path $repo 'game'             # mirrors the game root

# Refuse to write anywhere that isn't a Cyberpunk install.
if (-not (Test-Path (Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'))) {
  throw "Cyberpunk2077.exe not found under '$GameDir'. Pass -GameDir."
}

# The only paths this script writes in the install.
$owned = @(
  'r6\scripts\StealthWeaponDrops',
  'r6\tweaks\StealthWeaponDrops'
)
foreach ($rel in $owned) {
  $from = Join-Path $src $rel
  $to   = Join-Path $GameDir $rel
  if (-not (Test-Path $from)) { continue }
  # /MIR: make the destination an exact copy. The /N* switches silence robocopy's report.
  robocopy $from $to /MIR /NJH /NJS /NP /NFL /NDL | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "robocopy failed for $rel (exit $LASTEXITCODE)" }
  Write-Host "deployed  $rel"
}

# Each dependency is detected by a file it always installs.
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
