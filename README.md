# Stealth Weapon Drops (Cyberpunk 2077)

Enemies only drop a weapon they're holding. Take one out from stealth while its hands are empty, and you get nothing. This mod adds the enemy's own primary weapon to its body's loot.

Works on kills and non-lethal takedowns of unalerted enemies.

## Install
1. Install the requirements: [RED4ext](https://www.nexusmods.com/cyberpunk2077/mods/2380), [redscript](https://www.nexusmods.com/cyberpunk2077/mods/1511), [TweakXL](https://www.nexusmods.com/cyberpunk2077/mods/4197), [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780).
2. Unzip the [latest release](../../releases/latest) into your `Cyberpunk 2077` folder.

To uninstall, delete `r6\scripts\StealthWeaponDrops` and `r6\tweaks\StealthWeaponDrops`.

## How it works
When an enemy goes down:
1. If it was alerted or in combat, stop.
2. If it dropped or lost its weapon, stop.
3. If it already has its primary weapon, stop.
4. Otherwise, the game's own equipment function gives it the weapon it would have drawn. The game's own function then rolls its rarity, based on your level.

It skips:
- enemies the game marks as never dropping weapons, such as police;
- enemies whose primary weapon set includes quest items, grenades, fists, arm cyberware or an iconic in your inventory.

Some bodies also hold a random extra weapon. That comes from the game.

**Not fully tested:** bosses, non-lethal takedowns and dual-wielders.

## Settings
Edit `r6\tweaks\StealthWeaponDrops\config.yaml`, then restart the game.

| Key (`SWD.Config.`) | Default | Meaning |
|---|---|---|
| `enabled` | `true` | Master switch |
| `includeNonLethal` | `true` | Include non-lethal takedowns |
| `denyCharacters` | `[]` | Character records to skip, e.g. `Character.xyz` |
| `debug` | `false` in releases | Log each downed enemy. With Cyber Engine Tweaks, see `bin\x64\plugins\cyber_engine_tweaks\gamelog.log` |

## Development
`game\` mirrors the game folder and is what ships. The code comments explain the details.

```powershell
.\tools\check.ps1 -GameDir "<game folder>"     # compile check, doesn't touch the game
.\tools\deploy.ps1 -GameDir "<game folder>"    # install a test build
.\tools\package.ps1 -Release                   # build the release zip in dist\
```

In-game tests: [tools/TEST-CHECKLIST.md](tools/TEST-CHECKLIST.md)

## Credits
The creators of RED4ext, redscript, TweakXL and Codeware, the [CDPR Modding Documentation](https://github.com/CDPR-Modding-Documentation) project, and the CopKiller mod.
