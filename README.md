# Stealth Weapon Drops (Cyberpunk 2077)

In vanilla, an enemy only drops the weapon it is **holding** when it goes down. If you kill or knock out an unalerted enemy from stealth, it usually isn't holding its gun and doesn't have it in its inventory either, so there's nothing to loot. Bosses you one-shot before they draw have the same problem.

This mod checks every downed enemy. If it didn't drop a weapon and doesn't have its own, the mod has the game give it one, so you can loot it from the body.

## How it decides
The game already has functions that equip living enemies. About a second after an enemy is killed or knocked out, the mod uses them on the body:

1. **Did it drop its weapon?** If so, stop. This covers a held weapon that is now on the ground (ordinary kills), the game's own "dropped" flag (set when you grapple an enemy), and a weapon it lost earlier in the fight.
2. **Does it already have its primary weapon?** If so, stop. (`HasEquipment`)
3. **Give it its primary weapon.** (`AddRecordEquipment`)

The game picks the weapon, seeded by the enemy's ID, so it's the one the enemy would have drawn in a fight. Some bodies also hold a random weapon that the enemy never used. The mod leaves it there, so those bodies have two.

**It never gives a weapon when:**
- the enemy's record says it never drops one (`DropsWeaponOnDeath = false`, e.g. civilians);
- its primary set has no lootable weapon, or includes a quest item, grenade, fists or arm cyberware;
- its primary set includes an iconic you already own;
- the enemy is on the deny list.

## Requirements
Install these first, each from Nexus.

| Mod | Installs to |
|---|---|
| [RED4ext](https://www.nexusmods.com/cyberpunk2077/mods/2380) | `red4ext\`, `bin\x64\` |
| [redscript](https://www.nexusmods.com/cyberpunk2077/mods/1511) | `engine\`, `r6\config\`, `r6\scripts\` |
| [TweakXL](https://www.nexusmods.com/cyberpunk2077/mods/4197) | `red4ext\plugins\TweakXL\` |
| [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780) | `red4ext\plugins\Codeware\` |

ArchiveXL isn't needed: the mod adds no assets.

## Install / uninstall
Unzip `StealthWeaponDrops-<version>.zip` into your `Cyberpunk 2077\` folder (the one with `bin\` and `r6\`), or install it with Vortex or MO2. It adds only:

```
Cyberpunk 2077\
  r6\scripts\StealthWeaponDrops\   redscript (compiled by the game at launch)
  r6\tweaks\StealthWeaponDrops\    config.yaml (TweakXL)
```

To uninstall, delete those two folders. The mod writes nothing into your saves.

## Settings
Edit `r6\tweaks\StealthWeaponDrops\config.yaml`, then restart the game.

| Key | Default | Meaning |
|---|---|---|
| `SWD.Config.enabled` | `true` | Master switch |
| `SWD.Config.debug` | `true` in test builds, `false` in releases | Writes a diagnostic block per downed enemy (lines tagged `[SWD]`). See [Log file](#log-file) |
| `SWD.Config.includeNonLethal` | `true` | Also handle knockouts, not only kills |
| `SWD.Config.resolveDelay` | `1.0` | Seconds to wait before deciding, so vanilla's drop and loot happen first |
| `SWD.Config.denyCharacters` | `[]` | Character records that never get a weapon, e.g. `Character.xyz` |

### Log file
With Cyber Engine Tweaks installed, the mod's log lines go to `bin\x64\plugins\cyber_engine_tweaks\gamelog.log`. Cyber Engine Tweaks isn't required by the mod; where the lines go without it hasn't been checked. `r6\logs\redscript_rCURRENT.log` holds only script compile results.

## Development

### Layout
```
game\                     mirrors the Cyberpunk 2077 root; exactly what ships
  r6\scripts\StealthWeaponDrops\
    StealthWeaponDrops.reds   decision logic + game hooks
    SWDConfig.reds            reads the config.yaml settings
    SWDLog.reds               diagnostic log formatting
  r6\tweaks\StealthWeaponDrops\config.yaml
tools\
  check.ps1     compile-check with the game's own redscript compiler, in %TEMP% (never touches the install)
  deploy.ps1    copy game\ into the install (default F:\SteamLibrary\...\Cyberpunk 2077)
  package.ps1   build dist\StealthWeaponDrops-<VERSION>.zip  (-Release turns debug logging off)
  TEST-CHECKLIST.md   in-game test script
VERSION         release version used by package.ps1
```

### Workflow
```powershell
.\tools\check.ps1               # must print COMPILE OK
.\tools\deploy.ps1              # install into the game, then play
.\tools\package.ps1 -Release    # zip for distribution
```
Run `Get-Help .\tools\<script>.ps1 -Full` for details on each script.

### Code map (`StealthWeaponDrops.reds`)
| Piece | Role |
|---|---|
| `@wrapMethod(NPCPuppet) OnIncapacitated` | Entry point. Vanilla calls it once per enemy, for a kill or a knockout. Snapshots the hands before vanilla runs, then schedules `Resolve` |
| `@wrapMethod(ScriptedPuppet) DropItemFromSlot` / `DropWeaponFromSlot` | Records on the enemy (`m_swdLostWeapon`) that it lost a weapon before going down |
| `SWDSystem.DroppedWeapon` | Question 1: held item now on the ground (ordinary kills), `m_droppedWeapons` (grapples, set by `DropHeldItems`), `m_swdLostWeapon` |
| `SWDSystem.CanGivePrimary` | Safety check on the primary set, because `AddRecordEquipment` gives all of it |
| `SWDSystem.Resolve` | Runs the rules and question 1, then vanilla's `HasEquipment` and `AddRecordEquipment` |

All state is per enemy (added fields plus the snapshot held by the delay callback). There are no global lists and nothing is written to saves.

### Compiler notes
- `tools\check.ps1` runs `engine\tools\scc.exe -compile <tmp>\r6\scripts <tmp>\r6\cache\final.redscripts`. `scc` treats the parent of the `-compile` folder as the game's `r6` folder ([source](https://github.com/jac3km4/redscript/blob/master/crates/scc/cli/src/main.rs)), so the script builds a temporary folder laid out like the game.
- The installed `scc` accepts only one `-compile` folder, and this redscript version has no `continue` statement.

### References
- [CDPR script dump](https://github.com/CDPR-Modding-Documentation/Cyberpunk-Scripts): `aiCoreTasks.script` (`AddWeapon`, the vanilla task this mod mirrors), `transactionSystem.script` (`CalculateEquipmentItems`), `scriptedPuppet.script` (`HasEquipment`, `AddRecordEquipment`, `DropHeldItems`, `DropItemFromSlot`, `DropWeaponFromSlot`), `NPCPuppet.script` (`OnIncapacitated`), `item.script` (`GetConnectedItemDrop`)
- [redscript](https://github.com/jac3km4/redscript)
