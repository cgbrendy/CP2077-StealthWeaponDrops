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
| 1 | **Stealth kill** an unalerted gang member (takedown or silenced headshot) | Body loot has the enemy's own weapon, sometimes plus a random one |
| 2 | **Non-lethal takedown** of an unalerted gang member | Same as test 1 |
| 3 | **Alert** an enemy so it draws, then kill it | Vanilla ground drop only. The body gets **no** extra weapon |
| 4 | Kill an enemy whose weapon **broke or jammed** during the fight, if you can | No extra weapon |
| 5 | Kill a **civilian** | Nothing added |
| 6 | One-shot a **boss or named enemy** from stealth, ideally one with a known iconic | Exactly one iconic, never two |
| 7 | **Reload** before test 1 and repeat it on the same enemy | Same weapon both times |
| 8 | **Mech or drone** | Ignored (no log block) |

## After playing
Quit the game and send me your notes. I'll read `r6\logs\redscript_rCURRENT.log` from the install. If I can't open it, paste the `[SWD]` lines.

## What the log tells us
Each downed enemy gets one block. It starts with `==== NPC down:` and ends with `DECISION:`.

- **`inventory weapon: ... own=`.** `own=false` is a random weapon the enemy never used; the mod ignores it and still gives the enemy's own weapon. `own=true` means its own weapon was already there, so the mod skips.
- **The `GIVEN ... q= lvl= tier=` line compared with the tier you saw.** Shows whether the weapons we create have the right quality and level compared with vanilla drops.
- **`DECISION: skip (dropped: ...)`.** Which drop signal fired. Check that it matches what you saw.
