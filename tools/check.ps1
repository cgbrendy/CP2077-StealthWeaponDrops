<#
.SYNOPSIS
  Compile-checks the mod with the game's own redscript compiler, without
  touching the game install.

.DESCRIPTION
  scc.exe treats the parent of the folder given to -compile as the game's r6\
  folder, and needs a compiled script bundle to build against. See
  https://github.com/jac3km4/redscript/blob/master/crates/scc/cli/src/main.rs
  So this script builds a throwaway folder in %TEMP%\swd-scc-check laid out like
  the game:

    r6\scripts\StealthWeaponDrops\   our scripts
    r6\scripts\_Codeware\            Codeware's scripts (declares ModLog)
    r6\scripts\_TweakXL\             TweakXL's scripts
    r6\cache\final.redscripts        copy of the game's vanilla script bundle

  and runs:
    scc.exe -compile <tmp>\r6\scripts <tmp>\r6\cache\final.redscripts

  The compiler's log, including every error with file:line, is printed and also
  saved in <tmp>\r6\logs\redscript_rCURRENT.log.

  Only files in %TEMP% are written. The game's r6\cache is only read.

.PARAMETER GameDir
  Root of the Cyberpunk 2077 install, used to find scc.exe, the vanilla bundle
  and the Codeware/TweakXL scripts.
  Default: F:\SteamLibrary\steamapps\common\Cyberpunk 2077

.EXAMPLE
  .\tools\check.ps1

.OUTPUTS
  Exit code 0 and "COMPILE OK" on success; scc's non-zero exit code on failure.

.NOTES
  - The vanilla bundle is r6\cache\final.redscripts.bk if it exists (redscript
    makes that backup when it compiles in place), otherwise
    r6\cache\final.redscripts. This install writes its modded output to
    final.redscripts.modded, so final.redscripts stays vanilla.
  - The installed scc accepts only one -compile folder, which is why dependency
    scripts are copied in rather than passed with extra -compile flags.
  - Other script mods in the install are not included. Copy them into
    <tmp>\r6\scripts by hand to check for conflicts with them.
#>
param(
  [string]$GameDir = "F:\SteamLibrary\steamapps\common\Cyberpunk 2077"
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$scc  = Join-Path $GameDir 'engine\tools\scc.exe'
if (-not (Test-Path $scc)) { throw "scc.exe not found at $scc (is redscript installed?)" }

# Pick the vanilla bundle to compile against (see .NOTES).
$cache = Join-Path $GameDir 'r6\cache'
$vanilla = Join-Path $cache 'final.redscripts.bk'
if (-not (Test-Path $vanilla)) { $vanilla = Join-Path $cache 'final.redscripts' }

# Build the throwaway game-shaped folder.
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'swd-scc-check'
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory -Force (Join-Path $tmp 'r6\scripts'), (Join-Path $tmp 'r6\cache') | Out-Null
Copy-Item $vanilla (Join-Path $tmp 'r6\cache\final.redscripts')
Copy-Item (Join-Path $repo 'game\r6\scripts\*') (Join-Path $tmp 'r6\scripts') -Recurse
foreach ($dep in 'Codeware', 'TweakXL') {
  $s = Join-Path $GameDir "red4ext\plugins\$dep\Scripts"
  if (Test-Path $s) { Copy-Item $s (Join-Path $tmp "r6\scripts\_$dep") -Recurse }
  else { Write-Warning "$dep scripts not found at $s" }
}

# Compile. scc prints its log to the console; the exit code tells us the result.
& $scc -compile (Join-Path $tmp 'r6\scripts') (Join-Path $tmp 'r6\cache\final.redscripts')
$code = $LASTEXITCODE
if ($code -eq 0) { Write-Host "`nCOMPILE OK" -ForegroundColor Green }
else { Write-Host "`nCOMPILE FAILED (exit $code) - full log: $tmp\r6\logs\redscript_rCURRENT.log" -ForegroundColor Red }
exit $code
