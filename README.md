# Emerald Lanes

An offline, single-player **2-lane pixel-art MOBA prototype** for Android (and desktop), built with **Godot 4.8**.
3v3 with bots on a 1408×1408 map: top and bottom lanes, a diagonal river, jungle camps and a central boss. Break a
lane's outer and inner tower, then destroy the enemy core.

![Gameplay](docs/gameplay.png)

## Highlights

- **4 heroes, pick on the menu:** Bramble (Marksman), Ember (Fighter), Tide (Mage), Valen (Assassin), 3 skills each.
- **Items:** tap quick-buy to get the next item in your hero's build (up to 4).
- **Jungle:** 4 guardian camps with buffs, plus the Ancient Warden boss in the centre.
- **Recall, Heal, minion waves, towers with anti-backdoor shields, kill callouts, sound effects.**
- 480×270 pixel art with a subtle CRT pass; fully offline.

## Screenshots

| Gameplay | Menu |
| --- | --- |
| ![Gameplay](docs/gameplay.png) | ![Menu](docs/menu.png) |
| Assisted skill aiming (lock reticle on a hero) | Dragging onto the cancel control |
| ![Assisted aiming](docs/aiming.png) | ![Cancel control](docs/cancel.png) |
| Basic-attack range circle after a sword tap (Bramble, 110 px) | Skill leveling: padlocks and `+` badges |
| ![Basic-attack range circle](docs/range.png) | ![Skill leveling](docs/leveling.png) |

![Result](docs/result.png)

## Running the game

Requirements: **Godot 4.8 stable** (standard build, GL Compatibility renderer). Nothing else is needed to play on
desktop or in the editor.

```bash
# From the project folder (emerald-lanes/)
godot --path .              # plays at 960x540 window, 480x270 logical viewport
# or open project.godot in the Godot 4.8 editor and press F5
```

On Android install the APK produced by CI (see [Android build](#android-build-github-actions)) or export it from the
editor with the `Android` preset.

## Controls

| Action | Touch | Keyboard / mouse |
| --- | --- | --- |
| Move | Drag the bottom-left joystick. Jungle walls block movement; the river does not | `WASD` / arrows |
| Basic attack (manual) | Tap the big sword button in the bottom-right (pulled 88 px in from the right and 72 px up from the bottom). One tap = one swing, holding does nothing extra; a tap during the last 0.32 s of the cooldown is buffered once. Every accepted tap flashes the role-based attack range circle for 0.65 s | `Space` (also flashes the range circle) |
| Choose next-hit target | Helmet button (bottom-left of the sword): next swing prioritises the nearest enemy hero in reach. Tower button (top-right of the sword): next swing prioritises the nearest vulnerable enemy structure in reach. Tap the active helper again to clear it | `Q` (hero), `E` (structure) |
| Learn / rank up a skill | Tap the pulsing green `+` badge on a skill button (shown while a point is banked and the skill can be ranked). With no badge, the skill button itself denies the cast and explains why | `4` `5` `6` (or numpad `4` `5` `6`) |
| Auto-level toggle | No touch control at present | `T` |
| Recall (3.2 s) | Recall button, bottom | — |
| Heal (30 % HP, 45 s cooldown, player only) | Button beside Recall | `H` |
| Buy next item | Quick-buy panel, top-right | — |
| Cast a skill | Tap or hold a learned skill `1` / `2` / `3` for assisted aim; release to cast at the locked target. Drag more than 11 px from the press point to switch to free aim, then release to cast that way. Unlearned skills show a padlock and are denied without spending a cooldown | Hold `1` `2` `3` for assisted aim; release to cast. Move the mouse more than 11 px from where the key was pressed to free-aim at the cursor |
| Cancel a cast | While aiming, release over the red `X` cancel control (top-right, pulled in to x = w − 130), or touch a second finger anywhere (a second finger on the sword cancels the skill and attacks instead; pause still pauses) | `Esc`, right-click or `Space` (cancels and attacks) while aiming; releasing over the `X` after free mouse aim also cancels |
| Pause / resume | `II` button at the top-right, then `RESUME` | `P`; `Esc` cancels an aim first and otherwise pauses / resumes |
| Restart match | `RESTART` on the pause screen, `PLAY AGAIN` on the result screen | `R` (pause / result), `Enter` (menu / result) |
| Debug overlay | — | `F3` |

Left clicks on the HUD work exactly like touches on desktop (`emulate_touch_from_mouse`). The `X` cancel control,
the `1` / `2` / `3` badges, the rank pips / padlocks / `+` badges and the gold bracket on the scoreboard are drawn
in the same original pixel style as the rest of the HUD.

### Skill leveling (MLBB-style)

- **Points and caps.** Every hero starts at level 1 with 1 skill point and gains one more per level, 15 in total at
  level 15. Skills 1 and 2 hold up to **6 ranks** each and are both learnable from level 1. The ultimate (skill 3)
  holds **3 ranks** and unlocks one rank at hero levels **4, 8 and 12** (6 + 6 + 3 = 15, so every point can always
  be spent eventually). Maximum level is 15.
- **Fresh manual player.** You start with ranks `[0, 0, 0]` and `POINTS 1`; all three buttons show a padlock and
  the learnable ones pulse a green `+` badge. Tapping the badge (or `4`/`5`/`6`) spends a point: the button flashes
  a gold ring and float-text reads e.g. `THORN SHOT RANK 1`. Rank pips (6 / 6 / 3) sit at the bottom of each
  button, filled in the skill colour up to the current rank; a locked button is dimmed with a padlock and its ring
  greyed out.
- **AUTO.** `T` toggles auto-leveling and spends banked points along `Data.SKILL_ORDER`. The `AUTO` pill drawing code
  exists in `hud.gd` but is not currently called, so there is no on-screen toggle.
- **Default plan** (`SKILL_ORDER`, used by AUTO, every bot and debug autoplay): S1 at level 1, S2 at 2, S1 at 3,
  ultimate at 4, S1 at 5–7 (S1 maxed at 7), ultimate at 8, S1 at 9 (already maxed), S2 at 10–11, ultimate at 12
  (ult maxed), S2 at 13–15. Checkpoints: L1 `[1,0,0]`, L4 `[2,1,1]`, L7 `[5,1,1]`, L8 `[5,1,2]`, L9 `[6,1,2]`,
  L12 `[6,3,3]`, L15 `[6,6,3]`. If manual spending left ranks that do not match the plan, the auto-leveler first
  catches up toward the plan prefix for the current level and then spends any remainder on the first learnable skill
  in plan order.
- **Denials.** `_can_upgrade_skill` requires a banked point, rank below the cap, and for the ultimate a rank below
  the number of unlocked ranks (0 below level 4, 1 at levels 4–7, 2 at 8–11, 3 at 12+). Denied taps flash the
  button and explain why:
  `ULTIMATE AT LV 4` (or the next gate, e.g. `ULTIMATE AT LV 8`), `SKILL NOT LEARNED - TAP +`, `NO SKILL POINT`
  or `SKILL MAXED`. Tapping a locked skill never starts aiming or a cooldown. Upgrades are ignored while aiming,
  dead, paused, after the match or under debug autoplay; a second finger during an aim cancels the aim first, as
  usual.
- **Rank-based values.** Skill power depends on rank, not directly on hero level: each skill stores `dmg_ranks`
  (and `shield_ranks` / `heal_ranks` for Tide's Wave Step and Ebb and Flow) and `Data.skill_rank_value(sk, key,
  rank)` reads a 1-based rank (rank 0 or a missing table returns 0, ranks past the table clamp to the last entry).
  Cooldowns, ranges, radii and cast times are unchanged. Bots skip rank-0 skills in every situation (trading,
  retreat panic dash/heal, out-of-combat heal) and never spend a cooldown on a locked skill.

### Map and camera

- **1408×1408**, 180° symmetric. Blue core (226, 1182) bottom-left, red core (1182, 226) top-right; fountains radius 68.
- **Two lanes**, 108 px wide: top along x = 226 and y = 226, bottom along y = 1182 and x = 1182.
- **Walkable:** 72..1336 on both axes, except jungle walls. The diagonal river can be waded anywhere; two bridge
  decks (s = 256 and 1152) cross it.
- The camera follows your hero; the minimap shows the whole map.

### Basic-attack range circle

- Tapping the sword button (or `Space`) shows a translucent cyan circle with a bright rim around the hero for
  **0.65 s** (`ATK_RANGE_TIME`), matching MLBB's range indicator style: soft fill, inner band, halo and crisp rim,
  fading out over the last 40 % of the timer.
- The radius is always the hero's **role-based basic reach** from `Data.hero_reach(kind)`: Bramble 110 px
  (4.58 U), Ember 34 px (1.42 U), Tide 104 px (4.33 U). It is drawn only while playing and alive, under the zone
  telegraphs and above the tower range hints.
- It is armed by `_player_basic_attack` / `_player_attack_now` for every accepted sword tap: a hit, a whiff or a
  tap buffered during the attack cooldown (the buffered follow-up refreshes it when it fires). A second finger on
  the sword during an aim cancels the aim and attacks, so it arms the circle too. The helmet/tower helpers, `Q`/`E`
  and skill casts never arm it; pausing, ending the match, hero death, restarting and entering debug autoplay clear
  or block it.

### Manual attacks, assisted aiming and cancelling

- **No automatic player attacks.** Bots keep their own AI; the human player only swings when the sword button or
  `Space` is pressed. A fresh swing starts the hero's normal cooldown.
- **Default target priority** is the nearest enemy minion in reach, then the nearest enemy hero, then the nearest
  vulnerable enemy structure (invulnerable towers/cores are ignored). Reach is measured from the hitboxes, so big
  structures can be hit from further than their centre suggests.
- **Helmet / tower helpers** are one-shot preferences for the next swing. Helmet only accepts enemy heroes; tower only
  accepts vulnerable enemy structures. If nothing valid is in reach, the swing whiffs (red button flash plus
  `NO ENEMY HERO IN RANGE` / `NO TOWER IN RANGE` / `NO TARGET IN RANGE`, throttled to one message every 0.75 s), the
  cooldown is not spent and the preference stays armed until a valid hit or until you toggle it off.
- **Assisted aim** locks the best enemy hero or minion (never structures or invulnerable targets) when a skill is
  pressed. Heroes get a 26 px bias over minions and siege engines a 6 px penalty. The search covers the skill's
  effective range first and then an 84 px extension; once locked, the target is sticky up to 90 px beyond that. The
  lock re-evaluates every tick, so the aim preview, reticle and cast direction follow the target.
- **Predictive lead** helps against moving targets: line skills lead by `0.9 × speed × distance / projectile_speed`
  capped at 44 px, and delayed AoE skills lead by `0.85 × speed × delay` capped at 34 px. Cast ranges and AoE radii
  are still enforced (the AoE preview clamps to cast range).
- **Self-cast skills** (Ember's Cinder Ring, Tide's Ebb and Flow) are untargeted, but still enter the aim state so
  they can be cancelled before release.
- **Free-aim override**: moving more than 11 px from the press point switches to manual aim, drops the lock for the
  rest of that press and aims relative to the button (touch) or at the cursor (mouse). A new press starts assisted
  again.
- **Cancelling** never spends cooldown, never spawns a projectile and never changes cooldown state; it only gives
  brief visual feedback on the cancel control. Pausing while aiming also clears the aim.
- Releasing the skill (with a lock, it casts at the tracked target; with no lock, along the current facing / joystick
  direction) goes through the normal skill pipeline, so cooldowns, rank-scaled values and projectiles follow the
  same rules. Only learned skills (rank 1 or higher, ultimate gated at levels 4 / 8 / 12) can start an aim.

`Debug overlay` (F3) shows state, camera position, hero AI states, structure health, the player's role / range
readout, per-hero positions and `RANKS a/b/c POINTS n AUTO ON/OFF`, and is meant for tuning.

## Game rules

- **Teams:** 3v3. You pick a hero; both teams field your pick plus the same two other heroes.
- **Win:** destroy the enemy core. Each lane has an outer (950 HP) and inner (1050 HP) tower, 64 dmg / 100 px /
  0.85 s. The core (1600 HP, 52 dmg, 106 px, 1.0 s) opens once **either** inner tower falls. A lost inner tower also
  gives the attackers Super Minions in that lane.
- **Jungle:** Azure Golems and Ember Drakes spawn at 0:12, respawn after 45 s, and grant 35 s buffs. The Ancient
  Warden spawns at 0:40, respawns after 75 s, and rewards the whole team.
- **Items (cost):** Swift Boots 240, Sunblade 420, Frost Mail 450, Arcane Tome 460, Stormfang 620, Emerald Crown 780.
  Stats and hero build orders are in `scripts/data.gd`.
- **Anti-backdoor shield**: when a hero damages an enemy structure and no minion of the attacker's team is within
  that structure's range, the damage is reduced by **60 %** (×0.4). Minion / turret damage is never reduced, and the
  shield drops to ×1.0 as soon as an allied minion stands inside the structure's range.
- **Minion waves:** every **30 s** from **0:10**, in both lanes: 3 Infantry, 2 Lancers, 1 Cannon.
- **Call of Charging (minion time scaling)**: every minion gains **+4 px/s** of movement speed per full match
  minute, capped at **+32 px/s** from 8:00 (Infantry / Lancer 46 → 78 px/s, Cannon 40 → 72, Super 44 → 76),
  announced once at 1:00 as `CALL OF CHARGING - MINIONS GROW STRONGER`. Spawning stats scale smoothly with match
  time (capped at 12:00) and slightly with the wave number `w`:
  HP × `(1 + 0.075·min(t/60, 12)) · (1 + 0.008·(w−1))` (×1.9 from time at 12:00), attack damage ×
  `(1 + 0.045·min(t/60, 12)) · (1 + 0.005·(w−1))` (×1.54), gold bounty × `(1 + 0.025·min(t/60, 12))` (×1.3);
  XP is flat. Helpers: `Data.minion_wave_hp_mult(wave, time)`, `minion_wave_dmg_mult(wave, time)`,
  `minion_gold_mult(time)` and `minion_speed(kind, time)`.
- **Minion types** (HP / damage / reach / aggro / attack interval / speed / radius / gold / XP / structure damage):

  | Minion | HP | Dmg | Reach | Aggro | Rate | Speed | Radius | Gold | XP | Vs structures |
  | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
  | Infantry (melee) | 250 | 14 | 20 | 58 | 1.0 s | 46 | 5.5 | 20 | 26 | ×1.0 |
  | Lancer (caster, ranged) | 170 | 21 | 66 | 78 | 1.2 s | 46 | 5.0 | 19 | 24 | ×1.0 |
  | Cannon (siege) | 520 | 32 | 84 | 94 | 1.45 s | 40 | 8.0 | 55 | 60 | ×1.6 |
  | Super Minion | 1100 | 55 | 30 | 70 | 1.1 s | 44 | 7.0 | 80 | 95 | ×1.8 |

- **Minion aggro (MARCH ↔ COMBAT FSM)**: every minion is in `MARCH` (following its route waypoint) or `COMBAT`.
  At each tick a marching minion scans its aggro range (radius 58 / 78 / 94 / 70 px + the target's radius) and
  switches to `COMBAT` with the first target found in strict priority order: **(1)** an enemy hero that is currently
  basic-attacking an allied hero (tracked for 2.5 s via `atk_target`), **(2)** the closest enemy minion, **(3)** the
  closest enemy hero, **(4)** the closest vulnerable enemy tower or core within aggro + structure radius + 24 px.
  Aggro is sticky with hysteresis: a target is kept while it stays within `aggro + target.radius + 30 px`
  (+24 px for structures) and is dropped — returning the minion to `MARCH` — when it leaves that leash, dies or
  becomes invulnerable. Ranged minions fire homing `minion_orb` / `siege_orb` projectiles; Infantry and Super
  Minions hit directly. Minions with `aggro <= 0` never pick a target.
- **Soft separation**: overlapping units are pushed apart each tick — allied minions aim for 1.35× the sum of
  their body radii with a light 22 % push each (so waves fan out instead of stacking), non-allied units use 0.85×
  with a stronger weighted push, and structures push every unit out to body radius + unit radius + 1 px. Positions
  are only accepted when walkable.
- **Minion rewards (last hit vs. proximity)**: when a **hero** lands the killing blow on an enemy minion, that hero
  banks **100 %** of the minion's gold bounty and sees a floating `+N` popup at the victim. When an **allied minion,
  turret or anything else** gets the kill, **80 %** of the bounty is split evenly (rounded per hero, minimum 1)
  among all living enemy heroes within **140 px** of the victim, each with a `+N` popup above their head. XP is
  shared evenly among all living enemy heroes within 140 px, plus the last-hitting hero if they were outside; with
  nobody in range, no gold or XP is paid.
- **Economy & progression**: last-hit minion bounties are 20 / 19 / 55 / 80 gold (Infantry / Lancer / Cannon /
  Super) before time scaling and 26 / 24 / 60 / 95 XP. Hero kills grant `110 + 25 × victim level` gold and
  `70 + 32 × victim level` XP; nearby allies get assists and `35 + 16 × victim level` XP. Level cap is **15** with
  the linear curve `xp_needed(level) = 80 + 30·(level−1)` (80 XP for level 2 up to 310 XP for level 15; 3850 XP in
  total). Gold is a score / bragging-rights currency in this prototype.
- **Heroes:** Bramble 550 HP, Ember 680, Tide 590, Valen 610 (base, growing per level).

### Role-based attack ranges

Hero basic attacks use the reach of their role. Ranges are stored as inclusive bands in **lane range units**
(1 U = 24 px) in `Data.ROLE_RANGES`, so every band converts directly to world pixels:

| Role | Standard basic attacks | Enhanced / ranged |
| --- | --- | --- |
| Tank | 1.4–3.5 U (melee) | 4.5–4.9 U (ranged / enhanced forms) |
| Fighter | 1.4–3.8 U (standard melee) | 4.0–5.0 U (enhanced / ranged states) |
| Assassin | 1.4–3.8 U (standard melee) | 4.0–4.5 U (ranged / hybrid forms) |
| Mage | 3.8–5.0 U (standard basic attacks) | 5.5 U (enhanced passive) |
| Marksman | 4.2–5.3 U (standard basic attacks) | 6.0–7.1 U (enhanced passives / skills) |
| Support | 2.8–3.2 U (melee) | 4.1–4.9 U (ranged) |

| Hero | Role | Basic reach | Enhanced reach | HUD readout |
| --- | --- | --- | --- | --- |
| Bramble | Marksman | 110 px = 4.58 U (band 4.2–5.3) | 160 px = 6.67 U (band 6.0–7.1) | `MARKSMAN 4.6/6.7U` |
| Ember | Fighter | 34 px = 1.42 U (band 1.4–3.8) | 108 px = 4.50 U (band 4.0–5.0) | `FIGHTER 1.4/4.5U` |
| Tide | Mage | 104 px = 4.33 U (band 3.8–5.0) | 132 px = 5.50 U (band 5.5) | `MAGE 4.3/5.5U` |
| Valen | Assassin | 38 px | 102 px | — |

- Basic attacks in the live simulation (player sword taps, bot auto-attacks and the debug overlay's reach arc) all
  query `Data.hero_reach(kind)`, so each hero's melee/ranged reach follows its role band; existing basic reaches are
  unchanged (Bramble 110 px, Ember 34 px, Tide 104 px).
- Tapping the sword button (or `Space`) shows the cyan basic-attack range circle at that same
  `Data.hero_reach(kind)` radius for 0.65 s (see [Basic-attack range circle](#basic-attack-range-circle)).
- Enhanced reaches are stored per hero as `reach_enh` and exposed by `Data.hero_reach(kind, true)`: they define the
  reach budget for enhanced or ranged forms, passives and skills. Bramble's Thorn Shot line skill is 160 px =
  6.67 U, anchored in the Marksman enhanced band. These bands are data and validation hooks rather than separate
  in-match transformation states for the three launch heroes.
- Menu cards show each hero's role and basic/enhanced range readout, and the `F3` debug overlay adds the player's
  `ROLE`, range readout, pixel values and a dashed enhanced-reach arc around every hero.
- Tanks, Assassins and Supports are fully specified in `Data.ROLE_RANGES` (with Support's two standard bands stored as
  `basic` + `ranged`, not a fake enhanced band) ready for future heroes; `Data.ROLE_LIST`, `role_band_units`,
  `role_band_px`, `role_band_label`, `hero_role`, `hero_role_label`, `hero_reach`, `hero_reach_units` and
  `hero_range_text` are the shared accessors.
- **Skill points & ranks**: every hero level grants one skill point (1 at level 1, 15 at level 15). Ranks are capped
  at 6 / 6 / 3 and the ultimate unlocks one rank at hero levels 4, 8 and 12. Rank-1 values equal the old level-1
  values, and a skill's power depends only on its rank — not directly on hero level. Cooldowns, ranges, radii and
  cast times are fixed (per-rank damage, or damage / shield and heal for Tide's Wave Step and Ebb and Flow):

| Hero | Skill | Type / cooldown | Rank 1 | Rank 2 | Rank 3 | Rank 4 | Rank 5 | Rank 6 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Bramble | Thorn Shot (S1) | line, 160 px, 5 s, pierces | 62 | 84 | 106 | 128 | 150 | 172 |
| Bramble | Vine Dash (S2) | dash, 88 px, 7 s | 30 | 42 | 54 | 66 | 78 | 90 |
| Bramble | Bloom Burst (ult) | AoE, 120 px, r 40, 11 s | 60 | 115 | 175 | — | — | — |
| Ember | Flame Slash (S1) | slash 110°, 4.5 s | 58 | 78 | 98 | 118 | 138 | 158 |
| Ember | Blaze Dash (S2) | dash, 96 px, 7.5 s | 42 | 55 | 68 | 81 | 94 | 107 |
| Ember | Cinder Ring (ult) | self-AoE r 62, 10 s | 64 | 122 | 184 | — | — | — |
| Tide | Tide Bolt (S1) | line, 155 px, 4.5 s | 62 | 84 | 106 | 128 | 150 | 172 |
| Tide | Wave Step (S2) | dash, 78 px, 8 s; damage / shield | 18 / 50 | 25 / 72 | 32 / 94 | 39 / 116 | 46 / 138 | 53 / 160 |
| Tide | Ebb and Flow (ult) | heal, r 86, 14 s | 55 | 115 | 180 | — | — | — |
| Valen | Dauntless Sweep (S1) | slash 115°, 5 s | 65 | 86 | 107 | 128 | 149 | 170 |
| Valen | Vengeful Dash (S2) | dash, 102 px, 7.5 s | 55 | 72 | 89 | 106 | 123 | 140 |
| Valen | Final Harvest (ult) | slash 220°, 11.5 s | 110 | 175 | 245 | — | — | — |

- **Survivability:** fountain healing and out-of-combat regeneration. Respawn takes `5 + 1.9 × level` seconds.
- **Player attacks**: manual only — nothing swings without a sword tap or `Space`. The default priority is enemy
  minion → enemy hero → vulnerable structure; the helmet and tower helpers override that for one successful swing.
  Every accepted sword tap (hit, whiff or buffered) shows the basic-attack range circle for 0.65 s.
- **Player skills**: only learned skills can be aimed. Pressed and released to cast; assisted aim tracks enemy heroes
  and minions with predictive lead; dragging or moving the mouse more than 11 px switches to free aim. A cast can be
  cancelled before release without spending its cooldown.

### Tuning note

Pacing has not been re-measured across seeds on the 2-lane map. The current smoke-test seed ends at 4.35 minutes.

## Project layout

```
project.godot            Godot 4.8 project (480x270 viewport, expand aspect, nearest filter, GL Compatibility)
main.tscn                Root scene: a Node2D running scripts/game.gd
export_presets.cfg       "Android" preset (arm64-v8a, debug keystore, launcher icons, no INTERNET permission)
scripts/
  data.gd                Gameplay tables (heroes, roles + range bands, skills with per-rank tables, minions,
                         structures on the 1408x1408 2-lane map, wave / Call of Charging / creep-reward /
                         anti-backdoor constants, lanes + river + bridge geometry, skill caps/order), tuning
                         constants, hud_layout(vp)
  game.gd                Simulation: input, manual attack + range circle, assisted aim/cancel, skill leveling and
                         auto-level, match state, 60 Hz fixed tick, lane waves, minion aggro FSM + soft separation,
                         creep last-hit / proximity rewards, anti-backdoor shield, combat, projectiles, zones,
                         lane-aware bot AI, 2D follow camera, seeded RNGs
  sfx.gd                 Sound effects
  render.gd              World renderer: 1408x1408 background, lanes, river/bridges, structures, sprites, FX,
                         attack range circle, aim previews, reticle
  hud.gd                 CanvasLayer HUD: reference-style in-match HUD (whole-map minimap, hero card + POINTS/AUTO
                         strip, scoreboard, gold/KDA, inward joystick, sword + helper buttons, skill arc with rank
                         pips / padlocks / "+" badges, cancel), menu, pause, results, debug
  art.gd                 5x7 bitmap pixel font, panels, bars, texture cache (textures cached at runtime)
  art_data.gd            Generated base64 PNG atlas (do not edit by hand; rebuilt by tools/build_assets.py)
icon*.png                Launcher icons (192x192 legacy, 432x432 adaptive foreground/background)
shaders/
  crt.gdshader           Default subtle CRT pass: alpha-blended scanlines and vignette
tests/
  smoke.gd               Headless test: bots play a full 3v3 match + invariant checks (exit code 0/1)
  controls.gd            Headless test: human controls, inward HUD layout, manual attack, assisted aim, cancel paths
  leveling.gd            Headless test: MLBB-style skill leveling (rank tables, auto plan, + badges / 4-5-6 / AUTO,
                         ult gates, denials, rank-scaled values, bot skipping of locked skills)
  creeps.gd              Headless test: MLBB-style creeps (aggro priority FSM + leash, last-hit vs proximity
                         rewards + popups, super-minion waves, anti-backdoor shield, soft separation, Call of
                         Charging movement, fixed 60 Hz tick, seeded-RNG determinism)
  world.gd               Headless test: walkability, lanes, bridges, camera, attack range circle
  crt.gd                 Headless test: CRT layer order, input-transparent overlay, shader wiring, virtual-height lock
  waves.gd               Headless test: wave cadence and composition, Call of Charging, super minions
  towers.gd              Headless test: 10-structure layout, symmetry, unlock order, routes, travel times
  roles.gd               Headless test: six-role range table, hero role mapping, basic reach enforcement, enhanced anchors
  shot.gd, shot.tscn     Deterministic screenshot harness (menu, play, aim, range, leveling, pause, ended, debug,
                         respawn, lowhp, victory)
tools/                   Pure-Python (stdlib only) asset generators; ignored by Godot via .gdignore
  build_assets.py        Entry point: rebuilds icon*.png, scripts/art_data.gd and tools/preview/*.png
  gen_bg.py              Background (1408x1408): grass + jungle props, 2 lanes, base plazas, diagonal river +
                         boss pools, 2 bridges, camp pads, decor, forest belt, stone frame
  sprites.py             Hero, minion (32x64), siege, super minion (48x48), structure and FX sprite sheets
  heroes_draft.py        Hero portrait poses used on the menu cards
  ui_icons.py            Original HUD icons: 3x3 skill sheet (32 px cells), sword, helmet/tower/cancel/coin/pause
  pixlib.py              Tiny RGBA pixel canvas + PNG writer
.github/workflows/android.yml   CI: smoke test + Android debug APK build & upload
docs/                    Screenshots used in this README
```

## Art pipeline

All in-game art is original and generated procedurally with the Python standard library only (no PIL / numpy):

```bash
python3 tools/build_assets.py
```

This rewrites `scripts/art_data.gd` (base64 PNGs embedded as string constants) and the launcher icons
`icon.png`, `icon_adaptive_fg.png`, `icon_adaptive_bg.png`. Only the launcher icons go through Godot's importer;
gameplay textures are created at runtime from the embedded base64 data, so the game also runs without an import
cache. `tools/ui_icons.py` is part of that pipeline and draws the original HUD art used through `Art.tex(...)`:

- `ui_skills` — 96×96 sheet, 3 hero rows × 3 skill columns in 32 px cells (icons for Thorn Shot / Leaf Dash /
  Bramble Burst, Flame Lance / Cinder Dash / Cinder Ring, Tide Bolt / Wave Step / Ebb and Flow).
- `ui_sword` — 40×40 basic-attack sword button icon.
- `ui_misc` — 120×24 sheet, five 24 px cells: helmet (hero-priority helper), tower (structure-priority helper), cancel
  cross, coin, and pause bars.

`tools/` is ignored by Godot (`.gdignore`) and screenshots in `docs/` are ignored the same way. The 16×16 coin is
cropped from `ui_misc` and drawn at native 1:1 pixels, the 12×12 pause bars are cropped and drawn at 2×, and the
other icons draw 1:1 from their sheets.

## Tests and tools

Nine headless suites; each prints `RESULT: PASS` and exits 0 on success:

```bash
for t in smoke controls leveling roles towers waves world creeps crt; do
  godot --headless --path . --script res://tests/$t.gd
done
```

### Screenshot harness

`tests/shot.tscn` drives the real renderer, so it needs a display (or Xvfb + Mesa llvmpipe on a headless box):

```bash
xvfb-run -a -s "-screen 0 1200x540x24" \
  godot --rendering-driver opengl3 --path . res://tests/shot.tscn -- /tmp/shots 960 540 play 3,22,48
# usage: -- <outdir> <width> <height> <scenario> [comma separated match seconds for "play"]
# scenarios: menu, play, aim, range, leveling, pause, ended, debug, respawn, lowhp, victory
```

Use `1200 540` to emulate a 20:9 phone (logical viewport 600×270). Scenarios use the same deterministic stepping as
the smoke test, so screenshots are reproducible. Captures include the default CRT overlay over the world; HUD and
menu pixels on layer 20 are rendered above it and stay untouched.

## Android build (GitHub Actions)

`.github/workflows/android.yml` runs on `ubuntu-24.04` for pushes to `main`, pull requests and manual dispatches:

1. Installs JDK 17 (Temurin) and the Android SDK (`platform-tools`, `build-tools;36.1.0`, `platforms;android-36`).
2. Downloads **Godot 4.8-stable** (Linux x86_64 editor binary) and extracts only `version.txt`,
   `android_debug.apk` and `android_release.apk` from the official export templates archive into
   `~/.local/share/godot/export_templates/4.8.stable/`.
3. Creates a debug keystore (`androiddebugkey` / `android`) and writes `~/.config/godot/editor_settings-4.8.tres` with
   the Android SDK path, Java SDK path and debug keystore settings (plus the `GODOT_ANDROID_KEYSTORE_DEBUG_*`
   environment variables).
4. Runs `godot --headless --path . --import` to import icons and build the project cache.
5. Runs the headless smoke test above.
6. Exports the `Android` preset: `godot --headless --path . --export-debug "Android" build/emerald-lanes-debug.apk`.
7. Verifies the APK with `apksigner verify` and uploads it as the **`emerald-lanes-debug-apk`** workflow artifact.

Download the APK from the workflow run's *Artifacts* section and sideload it (`adb install emerald-lanes-debug.apk`
or copy it to the phone and allow installing unknown apps). The APK is debug-signed, arm64-v8a only, landscape
(`sensorLandscape`), immersive fullscreen, and requests no Internet permission.

### Making a release build

CI intentionally ships only a debug-signed APK (no signing secrets in the repo). For a release build, create your own
keystore and either export from the Godot 4.8 editor (*Project → Export… → Android*) or run:

```bash
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=/path/to/release.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=your_key_alias
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=your_password
godot --headless --path . --export-release "Android" build/emerald-lanes-release.apk
```

Keep the keystore and passwords out of the repository (e.g. GitHub encrypted secrets) if you add a release workflow.

## Design notes and known limits

- Prototype: one map, 3v3 against bots, no online play, progression, settings screen or save data.
- Skillshots and AoE zones do not damage structures.
- All names, art and code assets are original. Godot Engine is MIT licensed.
