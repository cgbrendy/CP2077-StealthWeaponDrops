# Stealth Weapon Drops (Cyberpunk 2077)

In vanilla, an enemy only drops the weapon it is **holding** when it goes down. If you kill or knock out an unalerted enemy from stealth, it never drew its gun, so there's nothing to loot. Bosses you one-shot before they draw have the same problem.

This mod checks every downed enemy. If it didn't drop a weapon and doesn't have its own weapon in its inventory, the mod puts the weapon it *would* have drawn into the body's loot.

## How it decides
About a second after an enemy is killed or knocked out, the mod asks two questions.

1. **Did it drop its weapon?** Yes if any of these happened:
   - vanilla's normal death drop;
   - the weapon it was holding is now on the ground;
   - it lost the weapon earlier, because it broke or was dropped.
2. **Is its own weapon in its inventory?** That means its primary or secondary weapon. Weapons held in its hands count as inventory. Any other weapon is ignored and left in place, because a body can also hold a random weapon the enemy never used. Such a body ends up with two.

**If both answers are no,** it recomputes the enemy's loadout. That loadout is deterministic: the game seeds it from the enemy's ID, so it's the same weapon it would have drawn in a fight. The mod adds that weapon to the body.

**It never gives a weapon when:**
- the enemy's record says it never drops a weapon (`DropsWeaponOnDeath = false`, e.g. civilians);
- the weapon is a quest, grenade, cyberware or fist item, or hidden from the UI;
- it's an iconic you already own;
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
| `SWD.Config.debug` | `true` in test builds, `false` in releases | Writes a diagnostic block per downed enemy to `r6\logs\redscript_rCURRENT.log` (lines tagged `[SWD]`) |
| `SWD.Config.includeNonLethal` | `true` | Also handle knockouts, not only kills |
| `SWD.Config.resolveDelay` | `1.0` | Seconds to wait before deciding, so vanilla's drop and loot happen first |
| `SWD.Config.denyCharacters` | `[]` | Character records that never get a weapon, e.g. `Character.xyz` |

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
| `SWDSystem.DroppedWeapon` | Question 1: `m_droppedWeapons`, held item now on the ground, `m_swdLostWeapon` |
| `SWDSystem.OwnWeaponInInventory` | Question 2: any weapon from the computed loadout in `TransactionSystem.GetItemList(npc)` |
| `SWDSystem.Resolve` | Runs the rules and question 1, recomputes the loadout (`AIActionTransactionSystem.CalculateEquipmentItems`), asks question 2, then calls `Give` (`TransactionSystem.GiveItem`) |

All state is per enemy (added fields plus the snapshot held by the delay callback). There are no global lists and nothing is written to saves.

### Compiler notes
- `tools\check.ps1` runs `engine\tools\scc.exe -compile <tmp>\r6\scripts <tmp>\r6\cache\final.redscripts`. `scc` treats the parent of the `-compile` folder as the game's `r6` folder ([source](https://github.com/jac3km4/redscript/blob/master/crates/scc/cli/src/main.rs)), so the script builds a temporary folder laid out like the game.
- The installed `scc` accepts only one `-compile` folder, and this redscript version has no `continue` statement.

### References
- [CDPR script dump](https://github.com/CDPR-Modding-Documentation/Cyberpunk-Scripts): `transactionSystem.script` (`CalculateEquipmentItems`), `scriptedPuppet.script` (`DropHeldItems`, `DropItemFromSlot`, `DropWeaponFromSlot`), `NPCPuppet.script` (`OnIncapacitated`), `item.script` (`GetConnectedItemDrop`)
- [redscript](https://github.com/jac3km4/redscript)
