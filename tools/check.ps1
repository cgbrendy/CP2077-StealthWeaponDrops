<#
.SYNOPSIS
  Compile-checks the mod with the game's own redscript compiler (scc.exe) WITHOUT
  touching the game install. It builds a throwaway game-shaped folder in %TEMP%:
    <tmp>\r6\scripts\  = our scripts + Codeware + TweakXL scripts
    <tmp>\r6\cache\final.redscripts = copy of the game's vanilla bundle
  and runs:  scc.exe -compile <tmp>\r6\scripts <tmp>\r6\cache\final.redscripts
  (scc treats the parent of the -compile folder as the r6 dir; see
   jac3km4/redscript crates/scc/cli/src/main.rs). Exit code 0 = compiles.

.EXAMPLE
  .\tools\check.ps1
#>
param(
  [string]$GameDir = "F:\SteamLibrary\steamapps\common\Cyberpunk 2077"
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$scc  = Join-Path $GameDir 'engine\tools\scc.exe'
if (-not (Test-Path $scc)) { throw "scc.exe not found at $scc (is redscript installed?)" }

# Vanilla bundle: redscript keeps the original as final.redscripts.bk once it has
# compiled in place; with an output cache (.modded) final.redscripts stays vanilla.
$cache = Join-Path $GameDir 'r6\cache'
$vanilla = Join-Path $cache 'final.redscripts.bk'
if (-not (Test-Path $vanilla)) { $vanilla = Join-Path $cache 'final.redscripts' }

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

& $scc -compile (Join-Path $tmp 'r6\scripts') (Join-Path $tmp 'r6\cache\final.redscripts')
$code = $LASTEXITCODE
if ($code -eq 0) { Write-Host "`nCOMPILE OK" -ForegroundColor Green }
else { Write-Host "`nCOMPILE FAILED (exit $code) - full log: $tmp\r6\logs\redscript_rCURRENT.log" -ForegroundColor Red }
exit $code
