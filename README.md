# Stealth Weapon Drops (Cyberpunk 2077)

In vanilla, an enemy only drops the weapon it is **holding** when it goes down. If you kill or knock out an unalerted enemy from stealth, it never drew its gun, so there's nothing to loot. One-shot bosses have the same problem.

This mod works out the exact weapon that enemy would have drawn and puts it in the **body's loot**.

- **Exact weapon.** NPC loadouts are deterministic: the game seeds them from the NPC's entity ID. The mod recomputes the loadout with the game's own `AIActionTransactionSystem.CalculateEquipmentItems`, so you get the same weapon the NPC would have drawn.
- **Covers kills and non-lethal takedowns.**
- **Only fills the gap vanilla leaves.** It gives nothing when:
  - the NPC's record has `DropsWeaponOnDeath = false`, because vanilla never drops anything for it;
  - a weapon was in hand, or vanilla already dropped one;
  - the same weapon was dropped on the ground next to the body by any path, such as a disarm, a boss script or a quest;
  - the body already holds that weapon;
  - the weapon is an iconic you already own.
- **Never duplicates restricted items.** Weapons tagged quest, cyberware, grenade or fists are never recreated.

## Requirements
Install these first, each from Nexus:

| Mod | Installs to |
|---|---|
| [RED4ext](https://www.nexusmods.com/cyberpunk2077/mods/2380) | `red4ext\`, `bin\x64\` |
| [redscript](https://www.nexusmods.com/cyberpunk2077/mods/1511) | `engine\`, `r6\config\`, `r6\scripts\` |
| [TweakXL](https://www.nexusmods.com/cyberpunk2077/mods/4197) | `red4ext\plugins\TweakXL\` |
| [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780) | `red4ext\plugins\Codeware\` |

ArchiveXL is **not** needed: the mod adds no assets.

## Install
Unzip `StealthWeaponDrops-<version>.zip` into your `Cyberpunk 2077\` folder, the one that contains `bin\` and `r6\`, or install it with Vortex or MO2. It only adds these folders:

```
Cyberpunk 2077\
  r6\scripts\StealthWeaponDrops\   (redscript)
  r6\tweaks\StealthWeaponDrops\    (TweakXL config)
```

To uninstall, delete those two folders.

## Configuration
Edit `r6\tweaks\StealthWeaponDrops\config.yaml`, then restart the game. No recompile is needed.

| Key | Default | Meaning |
|---|---|---|
| `SWD.Config.enabled` | true | Master switch |
| `SWD.Config.debug` | true in test builds, false in releases | Detailed log per NPC, written to `r6\logs\redscript_rCURRENT.log` (lines tagged `[SWD]`) |
| `SWD.Config.includeNonLethal` | true | Also apply to knockouts |
| `SWD.Config.resolveDelay` | 1.0 | Seconds to wait so vanilla and quest drops land first |
| `SWD.Config.nearbyDropRadius` | 6.0 | Metres; a drop of the same weapon this close to the body counts as already dropped |
| `SWD.Config.denyCharacters` | [] | Character records that never get a weapon, e.g. `Character.xyz` |

## Development
```
game\                  mirrors the Cyberpunk 2077 root; this is exactly what ships
tools\check.ps1        compile-checks with the game's redscript compiler in %TEMP% (never touches the install)
tools\deploy.ps1       copies game\ into the install (default F:\SteamLibrary\...\Cyberpunk 2077)
tools\package.ps1      builds dist\StealthWeaponDrops-<VERSION>.zip  (-Release turns debug off)
tools\TEST-CHECKLIST.md  in-game test script
```

### How it works
1. `@wrapMethod(NPCPuppet) OnIncapacitated` takes a snapshot of the hand slots and the NPC's state at the moment it goes down. Vanilla calls this once, for death and for defeat.
2. `@wrapMethod(gameItemDropObject) OnGameAttached` records every weapon that lands in the world. This catches native `DropWeapons()` calls that redscript can't hook.
3. After `resolveDelay`, `SWDSystem.Resolve` runs the checks above, recomputes Primary (then Secondary) equipment, and gives the weapon to the body with `TransactionSystem.GiveItem`. That is the same way vanilla adds post-death loot.

Research references:
- [CDPR script dump](https://github.com/CDPR-Modding-Documentation/Cyberpunk-Scripts): `transactionSystem.script`, `scriptedPuppet.script` (`DropHeldItems`) and `NPCPuppet.script` (`OnIncapacitated`).
