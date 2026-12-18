# In-game test checklist (logging build)

## Before playing
1. Run `.\tools\check.ps1`. It must print `COMPILE OK`.
2. Run `.\tools\deploy.ps1`. All four dependencies should say `found`.
3. Launch the game. If a redscript error pops up at startup, copy its text.

## Tests
For each test, note:
- which enemy it was (gang or faction, roughly where);
- the **weapon name and tier you see in the body's loot**;
- anything lying on the ground next to the body.

| # | Test | Expected |
|---|------|----------|
| 1 | **Stealth kill** an unalerted gang member (takedown or silenced headshot) | Body loot has 1 weapon |
| 2 | **Non-lethal takedown** of an unalerted gang member | Body loot has 1 weapon |
| 3 | Stealth-kill an unalerted **cop** | Body loot has 1 weapon |
| 4 | **Alert** an enemy so it draws, then kill it | Vanilla ground drop only. The body gets **no** extra weapon |
| 5 | Kill an enemy whose weapon **broke or jammed** during the fight, if you can | No extra weapon |
| 6 | Kill a **civilian** | Nothing added |
| 7 | One-shot a **boss or named enemy** from stealth, ideally one with a known iconic | Exactly one iconic, never two |
| 8 | **Reload** before test 1 and repeat it on the same enemy | Same weapon both times |
| 9 | **Mech or drone** | Ignored (no log block) |

## After playing
Quit the game and send me your notes. I'll read `r6\logs\redscript_rCURRENT.log` from the install. If I can't open it, paste the `[SWD]` lines.

## What the log tells us
Each downed enemy gets one block. It starts with `==== NPC down:` and ends with `DECISION:`.

- **`inventory weapon: ... droppable=true` on a stealth kill.** Unalerted enemies already carry their gun in inventory. If the gun still didn't show in the body's loot, the item exists but is hidden. Then the fix is to make that item lootable instead of skipping, which also keeps the quality the game rolled for it.
- **The `GIVEN ... q= lvl= tier=` line compared with the tier you saw.** Shows whether the weapons we create have the right quality and level compared with vanilla drops.
- **`DECISION: skip (dropped: ...)`.** Which drop signal fired. Check that it matches what you saw.
