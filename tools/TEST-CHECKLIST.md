# In-game test checklist (v0.1 logging build)

**Setup.** Run `tools\deploy.ps1` and launch the game.

**Check it loaded.** Open `r6\logs\redscript_rCURRENT.log` and confirm there are no compile errors. Search for `[SWD]`: the lines appear once you take an NPC down. If the game shows a redscript error popup at launch, copy its text.

**Making notes.** Use the save or area of your choice. For each test, jot down:
- the NPC (gang or faction, roughly where);
- what you saw in the body's loot: the weapon name and its quality or tier;
- anything on the ground.

The log has the rest.

| # | Test | Expected |
|---|------|----------|
| 1 | **Stealth kill** an unalerted gang member, using a takedown or a silenced headshot | Body loot contains 1 weapon. Note its name and tier. |
| 2 | **Non-lethal takedown** of an unalerted gang member | Body loot contains 1 weapon |
| 3 | Stealth-kill an unalerted **cop** (NCPD) | Body loot contains 1 weapon |
| 4 | **Alert** an enemy so it draws its gun, then kill it | Vanilla drops the gun on the ground. **No** second weapon in the body. |
| 5 | Kill an enemy in a **firefight** right after it disarms or its weapon breaks, if you can | No duplicate |
| 6 | Kill a **civilian** or other non-combat NPC | Nothing added; the log may say `DropsWeaponOnDeath=false` |
| 7 | **Boss or named enemy** one-shot from stealth, ideally one with a known iconic | Exactly one iconic: either vanilla's or ours, never both |
| 8 | **Reload** the save before test 1 and repeat it on the same NPC | Same weapon as the first time |
| 9 | **Mechs or drones** | Ignored |

**Afterwards.** Leave the game and send me the notes. I'll read `r6\logs\redscript_rCURRENT.log` directly from the install. If I can't open it, copy the `[SWD]` lines and paste them.

**What I'll look for in the log:**
- `inventory weapon:` lines on unalerted NPCs tell me whether they already carry the gun. If they do, the body-inventory check is too strict.
- The `GIVEN ... q= lvl= tier=` line compared with the tier you saw tells me whether the quality and level scaling is right.
- `drop-registry:` lines around a boss kill tell me how iconics are delivered.
