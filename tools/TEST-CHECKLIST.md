# In-game test checklist (logging build)

## Before playing
1. Run `.\tools\check.ps1`. It must print `COMPILE OK`.
2. Run `.\tools\deploy.ps1`. All four dependencies should say `found`.
3. Launch the game. If a redscript error pops up at startup, copy its text.

## Tests
For each test, note:
- which enemy it was (gang or faction, roughly where);
- the **weapons you see in the body's loot**;
- anything lying on the ground next to the body.

Loot every weapon, from the body and the ground. The log records the rarity you actually receive, and a second copy of a gun often only shows up there.

| # | Test | Expected |
|---|------|----------|
| 1 | **Stealth kill** an unalerted gang member (takedown or silenced headshot) | Body loot has the enemy's own weapon, sometimes plus a random one. Rarities vary after pickup, not all white |
| 1b | Stealth-kill an unalerted enemy that has **put its weapon away** | Same as test 1 |
| 2 | **Non-lethal takedown** of an unalerted gang member | Same as test 1 |
| 3 | **Alert** an enemy so it draws, then kill it | Vanilla ground drop only. The log says `skip (not unalerted: ...)` |
| 4 | Kill an enemy whose weapon **broke or jammed** during the fight, if you can | No extra weapon |
| 5 | Kill a **civilian** | Nothing added |
| 6 | One-shot a **boss or named enemy** from stealth, ideally one with a known iconic | Exactly one iconic, never two |
| 7 | **Reload** before test 1 and repeat it on the same enemy | Same weapon both times |
| 8 | **Mech or drone** | Ignored (no log block) |
| 9 | Stealth-kill a **dual-wielder** (two pistols) | One normal pistol you can loot, and no broken or leftover second one |

## After playing
Quit the game and send me your notes. I'll read `bin\x64\plugins\cyber_engine_tweaks\gamelog.log` from the install. If I can't open it, paste the `[SWD]` lines.

## What the log tells us
Each downed enemy gets one block. It starts with `==== NPC down:` and ends with `DECISION:`.

- **`DECISION: gave ...`.** The weapon should be in the body's loot. Dual-wielders list two items; the `Left_Hand` one is hidden.
- **`DECISION: FAILED to give ...`.** The game didn't add the weapon. Tell me which enemy it was.
- **`DECISION: skip (already has ...)`.** The enemy's own weapon was already on the body, so it should be lootable. Check that it was.
- **`DECISION: skip (not unalerted: ...)`.** The enemy was alerted or fighting, so the mod left it alone.
- **`DECISION: skip (dropped: ...)`.** Check that you saw the weapon on the ground.
