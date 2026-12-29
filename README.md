# Emerald Lanes

An offline, single-player **3-lane pixel-art MOBA prototype** for Android (and desktop), built with **Godot 4.8**.
You plus two bot allies fight three bots on a 2208×2208 square map with top, mid and bottom lanes, a diagonal river
crossed by three stone bridges, ten jungle camps and two boss pits. Ride your waves down any lane, break that lane's
outer, middle and inner tower and then destroy the enemy core. 480×270 pixel art in a GBA-style palette, original
heroes, original sprites, zero third-party assets, zero network code.

![Gameplay](docs/gameplay.png)

## Highlights

- **480×270 viewport with `expand` aspect** — on a 20:9 phone the logical viewport becomes 600×270 and reveals more
  of the map instead of letterboxing; 16:9, 20:9 and tablets all render without black bars. Nearest-neighbour
  filtering, pixel-snapped camera and sprites.
- **Subtle CRT look by default** — `shaders/crt.gdshader` is a single lightweight `canvas_item` pass that reads the
  screen texture once with nearest filtering and adds faint scanlines plus a gentle edge vignette. The overlay sits
  on `CanvasLayer` 10 (above the world, below the HUD on layer 20) and ignores mouse input, so the joystick, skill
  buttons, HP/KDA readouts and menu text stay crisp and fully usable. Scanlines are locked to the logical viewport
  height (270 rows at 16:9/20:9, 360 on 4:3) instead of physical device pixels, fade out below 2 physical pixels per
  row to avoid aliasing in small desktop windows, and use no barrel curvature, no chromatic aberration and no
  per-frame `TIME` animation, so they never shimmer while the camera scrolls.
- **Complete 3-lane match loop on a 2208×2208 map** — top, mid and bottom lanes with a diagonal river, three stone
  bridges, ten jungle camps and two boss pools; **9 towers + core per team** (outer → middle → inner in every lane)
  with the core exposed as soon as any lane's inner tower falls; hero levels 1–15, gold bounties, KDA tracking,
  respawn timers, fountain healing, out-of-combat regeneration, and a victory / defeat result screen with match stats.
- **MLBB-style minion creeps** — every lane spawns 3 Infantry (melee) + 2 Lancers (ranged) + 1 Cannon (siege) every
  30 s from 0:10, plus a **Super Minion** every wave in any lane whose enemy inner tower is down. Minions use a
  strict-priority 2-state aggro FSM (bodyguard hero → closest minion → closest hero → tower/core) with a leash,
  fan out through soft separation, and pay **last-hit gold** (100 % to the killer) or **proximity gold** (80 % split
  among nearby heroes) when an allied minion or turret gets the kill. **Call of Charging** adds +4 px/s of minion
  movement speed per minute (capped at +32 px/s from 8:00) and smoothly scales minion HP, damage and gold with match
  time and wave number. Towers cut incoming hero damage by 60 % while no enemy minion is inside their range.
- **Deterministic, data-driven simulation** — a fixed 60 Hz accumulator tick and seeded RNGs make autoplay matches
  reproducible; minion, wave, reward, shield and scaling constants live in `scripts/data.gd`.
- **MLBB-style skill leveling** — every hero level grants one skill point (15 at level 15). Skills 1 and 2 hold up
  to 6 ranks each and are both learnable from level 1; the ultimate holds 3 ranks, unlocked at hero levels 4, 8 and
  12, so the caps add up to exactly 15. A fresh manual player starts at level 1 with one banked point and all three
  skills locked behind padlocks; pulsing green `+` badges mark every skill that can be ranked right now, rank pips
  sit under each skill, and upgrading flashes a gold ring (`THORN SHOT RANK 2`). Rank up with the `+` badges or
  `4`/`5`/`6`; the `AUTO ON/OFF` pill (or `T`) hands spending to an MLBB-style priority plan (S1, S2, S1, ult, max
  S1 at level 7, ult at 8, second skill to 15). Bots and the debug-autoplay player auto-level. Damage, shields and
  heals come from per-rank tables, so skill power depends on rank, not directly on hero level.
- **3 original heroes, 3 aimed skills each, role-based attack ranges** — Bramble (Marksman), Ember (Fighter) and
  Tide (Mage) draw their reach from a six-role range table (Tank, Fighter, Assassin, Mage, Marksman, Support) with
  standard and enhanced/ranged bands in lane range units (1 U = 24 px). Line skillshots, dashes with shields,
  delayed AoE blasts, self-AoE novas, heals and slows. Tapping the sword (or `Space`) flashes a translucent cyan
  **basic-attack range circle** at the hero's role-based reach (Bramble 110 px, Ember 34 px, Tide 104 px) for
  0.65 s.
- **Bots that actually play all three lanes** — 1-1-1 lanes (Bramble mid, Tide and Ember on the sides); bots farm
  waves, trade with heroes, retreat to the fountain at low health, respect enemy tower range, siege with minion waves
  (or after an ace), rotate over the stone bridges and prioritise structures when a wave is crashing. They spend
  skill points automatically along the priority plan and never cast a locked skill.
- **Free 2D movement around the square map** — sand lanes, base plazas, the jungle grass and the three stone bridges
  are walkable; the diagonal river and its two boss pools block movement except on a bridge. During play the camera
  follows the hero in both axes (clamped to the 2208×2208 world) and walking never shakes it.
- **Reference-style battle HUD, thumb-friendly** — compact top-left minimap, hero card (portrait, name, `LV n`, HP
  bar with `HP x/y pct%`, yellow XP bar) and a `POINTS n` / `AUTO` skill strip; top-centre clock and
  `BLUE n VS n RED` scoreboard; top-right gold and `KDA` panel with the pause `II` button attached. The joystick,
  sword, helper buttons, skill arc and cancel control are pulled inward from the screen corners so both thumbs reach
  them on 16:9 and 20:9 phones, and the free bottom-centre gap holds the aim pill, preference banner and tutorial.
- **Manual basic attack, no auto-fire** — one tap on the sword button (or `Space`) makes one attack. Default target
  priority is enemy minion → enemy hero → vulnerable structure. The small helmet and tower buttons beside the sword
  arm a one-shot hero or structure preference for the next swing, and each has a clear miss message. Every accepted
  sword tap (hit, whiff or cooldown-buffered) shows the basic-attack range circle around the hero.
- **Assisted skill aiming with free-aim override and cancel** — press or hold a skill and it locks onto and tracks the
  best enemy hero or minion, leading moving targets. Drag more than 11 px from the press point to take over manually.
  A red `X CANCEL` control, a second finger, `Esc` or right-click cancels a cast without spending its cooldown.
- **Fully offline** — the Android preset requests no INTERNET permission; all gameplay art is generated by pure-Python
  tools and embedded into the game as base64 textures, so there are no missing-asset surprises.
- **CI-built APK** — the GitHub Actions workflow installs Godot 4.8 + Android SDK, runs a headless smoke test where
  bots play a full 3v3 match, exports the Android preset and uploads the debug APK.

## Screenshots

| Gameplay | Menu |
| --- | --- |
| ![Gameplay](docs/gameplay.png) | ![Menu](docs/menu.png) |
| Assisted skill aiming (lock reticle on a hero) | Dragging onto the cancel control |
| ![Assisted aiming](docs/aiming.png) | ![Cancel control](docs/cancel.png) |
| Basic-attack range circle after a sword tap (Bramble, 110 px) | Skill leveling: padlocks, `+` badges, `POINTS` / `AUTO` |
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
| Move | Hold and drag the joystick in the bottom-left (pulled 88 px in from the left and 72 px up from the bottom; a touch within 56 px of its centre grabs it). Walk anywhere on the map — lanes, jungle grass, base plazas — and cross the river on the three stone bridges | `WASD` / arrow keys |
| Basic attack (manual) | Tap the big sword button in the bottom-right (pulled 88 px in from the right and 72 px up from the bottom). One tap = one swing, holding does nothing extra; a tap during the last 0.32 s of the cooldown is buffered once. Every accepted tap flashes the role-based attack range circle for 0.65 s | `Space` (also flashes the range circle) |
| Choose next-hit target | Helmet button (bottom-left of the sword): next swing prioritises the nearest enemy hero in reach. Tower button (top-right of the sword): next swing prioritises the nearest vulnerable enemy structure in reach. Tap the active helper again to clear it | `Q` (hero), `E` (structure) |
| Learn / rank up a skill | Tap the pulsing green `+` badge on a skill button (shown while a point is banked and the skill can be ranked). With no badge, the skill button itself denies the cast and explains why | `4` `5` `6` (or numpad `4` `5` `6`) |
| Auto-level toggle | Tap the `POINTS n` / `AUTO` strip under the hero card on the `AUTO OFF` / `AUTO ON` pill | `T` |
| Cast a skill | Tap or hold a learned skill `1` / `2` / `3` for assisted aim; release to cast at the locked target. Drag more than 11 px from the press point to switch to free aim, then release to cast that way. Unlearned skills show a padlock and are denied without spending a cooldown | Hold `1` `2` `3` for assisted aim; release to cast. Move the mouse more than 11 px from where the key was pressed to free-aim at the cursor |
| Cancel a cast | While aiming, release over the red `X` cancel control (top-right, pulled in to x = w − 48), or touch a second finger anywhere (a second finger on the sword cancels the skill and attacks instead; pause still pauses) | `Esc`, right-click or `Space` (cancels and attacks) while aiming; releasing over the `X` after free mouse aim also cancels |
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
- **AUTO.** The `AUTO OFF` pill under the hero card (or `T`) toggles auto-leveling at any time while playing
  (even while dead; it is blocked under debug autoplay). The setting persists across restarts. Turning it on spends
  any banked points immediately along the `Data.SKILL_ORDER` priority plan and keeps spending on every level-up;
  turning it off banks points again.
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

### Walking the 2208×2208 map, stone bridges and the camera

- **The map.** The world is a 2208×2208 square, 180° rotationally symmetric around (1104, 1104): blue base is the
  bottom-left plaza (an ellipse rx 184 × ry 142 centred on (290, 1918), fountain at (190, 2000)) and red is the
  rotated top-right plaza (centre (1918, 290), fountain (2018, 208)). Three sand lanes (118 px wide) connect them:
  top runs up the left edge and across the top edge with a 135 px rounded corner at the top-left, bottom is its
  180° mirror on the bottom and right edges, and mid is the diagonal `x + y = 2208`. The diagonal river
  (`river_k(s)`, half width `62 + 3·sin(0.018·s)`) cuts across all three lanes, with wide oval boss pools
  (157 × 124 px) around (770, 770) and (1438, 1438). Ten jungle camps and the two boss pools are scenery / callouts
  in this prototype (no neutral monsters yet).
- **Walkable ground.** Anywhere inside the playable square `WALK_X/Y_MIN..MAX` = 92..2116 qualifies, inset by the
  unit's radius, except river water. Water (`Data.river_water_at`) is the diagonal river band outside a bridge or
  the two boss-pool ovals. `_move_entity` slides along water banks with per-axis fallback, so units never get stuck.
- **Stone bridges.** Three oriented rectangles in river coordinates (`s = (x+y)/2`, `k = (x−y)/√2`) cross the river
  at s = 350 (top-left lane corner), 1104 (map centre, mid lane) and 1858 (bottom-right lane corner); each is
  ±44 px along the river and ±108 px across it, is always walkable, and carries the sand lane across the water.
- **Free 2D camera.** During play `_camera_target()` is the player's position (alive or dead), clamped to the world
  bounds by half a viewport; the camera smoothly lerps toward it and snaps to whole pixels. In the menu the camera
  pans slowly across the blue half of the map. Walking never raises `shake`; hero deaths, structure kills and
  explosions still do. At 480×270 the camera shows a 480×270 window of the 2208×2208 world; the top-left minimap
  always shows the whole map with lanes, river, bridges, structures, heroes and minions.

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

- **Teams**: Blue = you (Bramble, mid) + Tide (top) + Ember (bottom); Red = Bramble (mid) + Ember (top) + Tide
  (bottom), the 180° rotation of the blue roster, so every matchup appears on both sides of the map. All six heroes
  start at their fountains; the player always controls the blue Bramble.
- **Win condition**: destroy the enemy core. Each team has **three towers in each of the three lanes** (tier 0
  outer → tier 1 middle → tier 2 inner) that become vulnerable in that order inside their lane; the core is
  invulnerable until **any** inner (tier 2) tower of its team is destroyed. Attacking an invulnerable structure shows
  `IMMUNE`. Destroying an inner tower also unlocks **Super Minions** for the opposing team's waves in that lane.
- **Structures** (20 total, 10 per team): outer 950 HP, middle 1000 HP, inner 1050 HP — every tower deals 64 dmg at
  100 px range every 0.85 s — and the core 1700 HP / 52 dmg / 106 px / 1.0 s. Blue towers stand at (285, 830/1230/1590)
  top, (899/714/534, 1309/1494/1674) mid and (1406/1006/646, 1923) bottom; every red structure is the 180° rotation
  `(2208 − x, 2208 − y)` of a blue one. Destroying a structure gives the killer hero +150 gold and every living ally
  +90 XP. A structure prefers the enemy hero that attacked an allied hero under it, then the closest enemy minion in
  range, then the closest enemy hero; shots hurt minions, heroes and the attacker who damages an enemy hero under the
  tower.
- **Anti-backdoor shield**: when a hero damages an enemy structure and no minion of the attacker's team is within
  that structure's range, the damage is reduced by **60 %** (×0.4). Minion / turret damage is never reduced, and the
  shield drops to ×1.0 as soon as an allied minion stands inside the structure's range.
- **Hero travel**: using the real movement code and lane-aware steering from its fountain, the slowest hero reaches
  its own outer tower in **12.77 s** to attack range / 13.90 s body-to-body (limit 18 s) and the enemy inner tower
  along the lane route in **33.48 s** (limit 42 s).
- **Minion waves**: a wave spawns in every lane for both teams every **30 s**, starting at **0:10** (0:40, 1:10,
  1:40, …). A standard wave is **3 Infantry (melee) + 2 Lancers (ranged `caster`) + 1 Cannon (siege)**; once the
  enemy inner (tier 2) tower in a lane is dead, that lane's waves for the other team also include a **Super Minion**
  every wave (announced as `SUPER MINION MARCHING TO LANE`). Minions follow waypoint routes offset 34 px from the
  lane centre lines so every wave clears structure bodies by ≥ 10 px, and mid-lane waves reach the map centre in
  **20.03 s** at base speed (11.83 s at 8:00) on both sides.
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
- **Heroes**: Bramble (Leaf Archer, Marksman, 550 HP), Ember (Flame Brawler, Fighter, 680 HP), Tide (Tide Mage,
  Mage, 590 HP). Max HP and basic attack damage grow linearly per hero level up to level 15; cooldowns are 4.5–14 s
  and start ready.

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
- **Economy & progression**: last-hitting minions grants gold (20 / 18 / 50) and XP (26 / 22 / 55; nearby allies
  share 60 % of the XP). Hero kills grant a bounty of `110 + 25 × victim level` gold and `70 + 32 × victim level` XP;
  nearby allies get assists and `35 + 16 × victim level` XP. Level cap is **15** with the linear curve
  `xp_needed(level) = 80 + 30·(level−1)` (80 XP for level 2 up to 310 XP for level 15; 3850 XP in total). Gold is a
  score / bragging-rights currency in this prototype.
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

- **Survivability**: fountain radius 72 heals 14 % max HP per second; out of combat for 4 s regenerates 1.2 % max HP
  per second. Respawn time is `5 + 1.9 × level` seconds (6.9 s at level 1, 22.1 s at level 9, 33.5 s at level 15).
- **Walking**: heroes and minions may walk on any walkable ground — sand lanes, jungle grass, both base plazas — and
  cross the diagonal river only on the three stone bridges (`WALK_X/Y` 92..2116, inset by unit radius); river water
  and the two boss pools block movement. During play the camera follows the player in 2D around the 2208×2208 world
  (alive or dead) and walking never shakes it.
- **Player attacks**: manual only — nothing swings without a sword tap or `Space`. The default priority is enemy
  minion → enemy hero → vulnerable structure; the helmet and tower helpers override that for one successful swing.
  Every accepted sword tap (hit, whiff or buffered) shows the basic-attack range circle for 0.65 s.
- **Player skills**: only learned skills can be aimed. Pressed and released to cast; assisted aim tracks enemy heroes
  and minions with predictive lead; dragging or moving the mouse more than 11 px switches to free aim. A cast can be
  cancelled before release without spending its cooldown.

### Tuning note

Bots and pacing were tuned with a 24-seed autoplay run on the v2 3-lane map (fixed 60 Hz simulation stepped at 30 Hz,
all six heroes bot-controlled, 1-1-1 lanes, blue roster Bramble mid / Tide top / Ember bot and red
roster Bramble mid / Ember top / Tide bot so the assignment is a 180° rotation of the map). With the 30 s wave
cadence from 0:10, 3 Infantry + 2 Lancers + 1 Cannon waves (plus Super Minions after an inner tower falls), Call of
Charging scaling, the anti-backdoor shield and the level-15 / rank-based skill system (`xp_needed(level) =
80 + 30·(level−1)`, 3850 XP total), the 24-seed run finishes in **6.16–13.57 minutes (average ≈ 9.40 min, median
≈ 8.86 min)**, with a dead-even **12–12 blue/red split**, 20 of 24 games between 7 and 13 minutes, zero invariant
failures and a peak of 66–70 live minions. Before the red roster was rotated, the old mirrored roster (red Ember mid
vs blue Bramble mid) gave red the strongest laner in mid and finished 6–16 blue/red over 22 seeds (avg 11.04 min).
The deterministic smoke seed ends at **9.05 min (543.0 s)** with a blue win (`winner=0`, `state=3`). If you change
structure HP, tower radius, respawn timers, wave cadence, wave scaling, creep rewards or the XP curve, re-run
`tests/smoke.gd`, `tests/waves.gd`, `tests/creeps.gd` and `tests/leveling.gd` and expect match length to move.

## Project layout

```
project.godot            Godot 4.8 project (480x270 viewport, expand aspect, nearest filter, GL Compatibility)
main.tscn                Root scene: a Node2D running scripts/game.gd
export_presets.cfg       "Android" preset (arm64-v8a, debug keystore, launcher icons, no INTERNET permission)
scripts/
  data.gd                Gameplay tables (heroes, roles + range bands, skills with per-rank tables, minions,
                         structures on the 2208x2208 3-lane map, wave / Call of Charging / creep-reward /
                         anti-backdoor constants, lanes + river + bridge geometry, skill caps/order), tuning
                         constants, hud_layout(vp)
  game.gd                Simulation: input, manual attack + range circle, assisted aim/cancel, skill leveling and
                         auto-level, match state, 60 Hz fixed tick, lane waves, minion aggro FSM + soft separation,
                         creep last-hit / proximity rewards, anti-backdoor shield, combat, projectiles, zones,
                         lane-aware bot AI, 2D follow camera, seeded RNGs
  render.gd              World renderer: 2208x2208 background, lanes, river/bridges, structures, sprites, FX,
                         attack range circle, aim previews, reticle
  hud.gd                 CanvasLayer HUD: reference-style in-match HUD (whole-map minimap, hero card + POINTS/AUTO
                         strip, scoreboard, gold/KDA, inward joystick, sword + helper buttons, skill arc with rank
                         pips / padlocks / "+" badges, cancel), menu, pause, results, debug
  art.gd                 5x7 bitmap pixel font, panels, bars, texture cache (textures cached at runtime)
  art_data.gd            Generated base64 PNG atlas (do not edit by hand; rebuilt by tools/build_assets.py)
icon*.png                Launcher icons (192x192 legacy, 432x432 adaptive foreground/background)
shaders/
  crt.gdshader           Default subtle CRT pass: nearest screen-texture read, viewport-locked scanlines, gentle vignette
tests/
  smoke.gd               Headless test: bots play a full 3v3 match + invariant checks (exit code 0/1)
  controls.gd            Headless test: human controls, inward HUD layout, manual attack, assisted aim, cancel paths
  leveling.gd            Headless test: MLBB-style skill leveling (rank tables, auto plan, + badges / 4-5-6 / AUTO,
                         ult gates, denials, rank-scaled values, bot skipping of locked skills)
  creeps.gd              Headless test: MLBB-style creeps (aggro priority FSM + leash, last-hit vs proximity
                         rewards + popups, super-minion waves, anti-backdoor shield, soft separation, Call of
                         Charging movement, fixed 60 Hz tick, seeded-RNG determinism)
  world.gd               Headless test: 2208x2208 walkability (grass/lanes/plazas, river, boss pools, 3 bridges),
                         2D follow camera (no walk shake), attack range circle timer and guards
  crt.gd                 Headless test: CRT layer order, input-transparent overlay, shader wiring, virtual-height lock
  waves.gd               Headless test: 30 s wave cadence from 0:10, wave composition, mid arrival, Call of Charging
                         speed/stat scaling and super-minion unlocks
  towers.gd              Headless test: 20-structure 3-lane layout + 180-degree symmetry, per-lane tier chain,
                         minion route clearance, hero travel times
  roles.gd               Headless test: six-role range table, hero role mapping, basic reach enforcement, enhanced anchors
  shot.gd, shot.tscn     Deterministic screenshot harness (menu, play, aim, range, leveling, pause, ended, debug,
                         respawn, lowhp, victory)
tools/                   Pure-Python (stdlib only) asset generators; ignored by Godot via .gdignore
  build_assets.py        Entry point: rebuilds icon*.png, scripts/art_data.gd and tools/preview/*.png
  gen_bg.py              Background (2208x2208): grass + jungle props, 3 lanes, base plazas, diagonal river +
                         boss pools, 3 stone bridges, camp pads, decor, forest belt, stone frame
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

### Headless smoke test

```bash
godot --headless --path . --script res://tests/smoke.gd
```

Lets bots play one full autoplay match with manual 30 Hz stepping (deterministic seed), checking every half second
that hero positions are finite and walkable, HP/level/cooldown bounds hold, minion HP and waypoint indices are valid,
structure HP stays within `[0, max_hp]` and the minion count stays bounded (≤ 120). It also checks menu/restart/pause/
debug keys, that the match reaches `ENDED` with a winner, and that the loser core is destroyed. At the start it
verifies MLBB-style leveling basics (the autoplay player auto-learns skill 1 at level 1, locked skill 2 is denied,
reaching level 2 auto-learns it and it casts), and the half-second invariant sweep checks every hero's ranks against
the 6 / 6 / 3 caps, the ultimate level gates, and that spent ranks + banked points always equals hero level. Prints
`SMOKE RESULT: PASS` and exits 0 on success. The deterministic baseline match ends at **9.05 min (543.0 s, blue wins, `winner=0`)**; expected
runtime is 1–2 minutes of wall time (one match of up to 25 simulated minutes).

### Headless wave tests

```bash
godot --headless --path . --script res://tests/waves.gd
```

Checks the 30 s wave interval and 0:10 first-wave start (no wave spawns before 0:10, and subsequent waves land at
0:40, 1:10 and 1:40), that the standard wave is 3 Infantry + 2 Lancers + 1 Cannon with distinct HP / damage / reach /
gold / XP per type, and that a lone mid wave reaches the map centre in **20.03 s** for both teams at base speed and
**11.83 s** at 8:00. Verifies the Call of Charging speed curve (+4 px/s per minute, +32 px/s cap reached at 8:00,
never decreasing, applied to actual minion movement and `_entity_velocity` while slows still stack), smooth
spawn-time stat scaling (HP +7.5 %/min, damage +4.5 %/min, gold +2.5 %/min, all capped at 12:00, multiplied by the
small per-wave factors; wave 11 at 5:00 has 1.485× HP, 1.28625× damage and 23 gold), that the 30 s cadence stays
fixed across 1:00 with `CALL OF CHARGING - MINIONS GROW STRONGER` announced once at ~60 s, and that killing an enemy
inner (tier 2) tower unlocks super minions only for the opposing team in that lane. Prints
`WAVES RESULT: PASS (0 failures)` and exits 0 on success (~3–4 s).

### Headless tower tests

```bash
godot --headless --path . --script res://tests/towers.gd
```

Checks the v2 20-structure layout (3 lanes × 3 towers + core per team, 180° rotational symmetry around the map
centre, 950 / 1000 / 1050 HP tower tiers, 100 px tower / 106 px core radius, towers on their lane centre lines and
cores on the plaza centres), that only the tier 0 outer tower of each lane starts vulnerable, and that damage is
refused until the previous tier in the same lane falls (outer → middle → inner per lane; skipping a tier never
exposes the next tower; the core unlocks as soon as any lane's inner tower falls). Walks the generated blue and red
waypoint routes at siege-unit radius to confirm every waypoint is walkable and every structure body is cleared by
≥ 10 px, and drives each hero from its fountain (with the real movement code and lane-aware steering) to show the
worst-case own outer tower is reached in **12.77 s** to attack range / **13.90 s** body-to-body (limit 18 s) and the
enemy inner tower via the lane route in **33.48 s** (limit 42 s). Prints `TOWERS RESULT: PASS (0 failures)` and exits
0 on success (~1 s).

### Headless creep tests

```bash
godot --headless --path . --script res://tests/creeps.gd
```

Covers the MLBB-style minion rules end to end: strict aggro priority 1–4 (enemy hero basic-attacking an allied hero
via `atk_target` within 2.5 s → closest enemy minion → closest enemy hero → vulnerable tower/core), stale / dead /
misdirected attack tracking, protected structures never targeted, and `aggro <= 0` inert minions; the `MARCH` ↔
`COMBAT` FSM, chase to reach, Infantry direct hits / Lancer orb projectiles, leash hysteresis (`aggro + radius +
30 px`), dropping aggro on death or when the target leaves the leash and resuming route marching; hero last-hit
rewards (100 % gold, `+N` popup at the victim, XP split among heroes within 140 px plus a distant last hitter) and
minion / turret proximity rewards (80 % gold pool split evenly with per-hero popups, shared XP, exact 140 px
boundary, no rewards without a nearby hero); the 60 % turret anti-backdoor shield on towers and the exposed core
(hero damage ×0.4 with no enemy minion in range, full damage once one is inside, minions never shielded); soft
separation (light allied 1.35× spacing, enemy 0.85× spacing, marching stacks fanning out, walkable results);
super-minion wave injection (7 vs 6 minions in the unlocked lane only, stats × multipliers, spawn slot behind the
Cannon, single announcement per wave index); Call of Charging movement at 0:00 vs 8:00 (46 → 78 px/s) and slows;
the fixed 60 Hz accumulator (2 ticks per 1/30 s frame, 0.05 s delta cap → 3 ticks, leftover time carried, 30 fps and
60 fps both produce 60 ticks per simulated second); and seeded determinism (two instances, repeat run and a
different seed; `_add_damage_ftext` uses the seeded `sim_rng` and accumulating popups consume no extra RNG). Prints
`CREEPS RESULT: PASS (0 failures)` and exits 0 on success (~25 s).

### Headless role tests

```bash
godot --headless --path . --script res://tests/roles.gd
```

Checks `Data.ROLE_RANGES` against the six requested role tables exactly (inclusive bands in 24 px units, labels and
melee/ranged/enhanced wording, Support's melee + ranged pair with no fake enhanced band), that every hero's role,
basic reach and enhanced reach sit inside its role band with the 24 px conversion, and that Bramble's 160 px Thorn
Shot equals the Marksman enhanced anchor. Then drives live player basic attacks for each hero to confirm a target
just inside `Data.hero_reach(kind)` is hit for basic attack damage (after the projectile lands for ranged heroes) and
a target just outside it whiffs without spending the swing; it also checks cross-role distances (85 px is out of
Ember's reach, 106 px is in Tide's and 114 px is in Bramble's). Prints `ROLES RESULT: PASS (0 failures)` and exits 0
on success (~1 s).

### Headless control tests

```bash
godot --headless --path . --script res://tests/controls.gd
```

Drives the human-control layer directly with bots frozen at 30 Hz simulation steps (no autoplay). It covers HUD
geometry at 16:9 (480×270) and 20:9 (600×270) including helper/cancel/skill overlap zones and the inward
thumb-friendly layout (joystick and sword 88 px in from the side / 72 px up from the bottom, cancel at x = w − 48,
thumb margins from the screen edges, the `POINTS` / `AUTO` strip and `+` badges clear of the helpers, and
`bottom_cx` centred in the free gap between the joystick and skill arc); `hud_layout(vp)` keys and hitboxes stay
coherent with the drawn controls. Manual basic attack (idle = no attacks, one tap = one shot, hold never repeats,
one-tap buffer, miss flash/message/throttle); helmet and tower preferences (arming, toggling, hit-testing overlaps,
priority, consumption, whiff behaviour, per-lane tower tier order, core unlocked after any lane's inner tower, and structure targeting); assisted aim lock,
stickiness, target tracking, line/AoE lead caps, acquisition/keep windows and ignore-structures rule; untargeted
self-cast/heal skills still entering the aim state; free-aim override; every cancel path (cancel control
hover/release, second finger, second finger on sword/helpers, pause while aiming, `Esc`, right-click, `Space`, key
release after cancel); hold-`1/2/3` plus mouse aiming; the docked joystick and multi-touch (second finger attacking
while moving); and the pause overlay buttons. Prints `CONTROLS RESULT: PASS (0 failures)` and exits 0 on success
(~1 s).

### Headless skill leveling tests

```bash
godot --headless --path . --script res://tests/leveling.gd
```

Checks the MLBB-style leveling rules end to end: `MAX_LEVEL` 15, caps 6 / 6 / 3, ultimate gates at hero levels
4 / 8 / 12, the 15-entry `SKILL_ORDER` plan spending exactly 6 / 6 / 3, every hero carrying per-rank tables with no
legacy level-scaling fields, rank values for all nine skills (including Tide's damage / shield split and Ebb and
Flow's heal), rank 0 / missing-table / overflow clamping, and the 80 + 30·(level−1) XP curve (3850 total). It then
checks fresh-match state (manual player `[0,0,0]` with 1 banked point, bots auto-learning S1, `auto_level`
persisting across restarts, debug autoplay auto-leveling), every auto-level checkpoint and fallback, tapping the
`+` badges (rank-up flash, floating text, denied-badge fallthrough), keys `4` / `5` / `6` and numpad, upgrade guards
(aiming, dead, paused, ended, autoplay), ultimate gate denials and `SKILL MAXED`, the `POINTS` / `AUTO` pill and `T`
toggle (including while dead and spending saved points on toggle-on), rank-scaled combat values independent of hero
level, locked-cast denials, and bots skipping rank-0 skills in trading, retreat panic (heal / dash) and
out-of-combat heal. Prints `LEVELING RESULT: PASS (0 failures)` and exits 0 on success (~1 s).

### Headless world tests

```bash
godot --headless --path . --script res://tests/world.gd
```

Checks the v2 square world: the 2208×2208 walkable square 92..2116 clamped by unit radius; sand lanes (top x=285,
bottom x=1923, mid diagonal x+y=2208), base plazas and jungle grass walkable; the diagonal river band and the two
oval boss pools blocking water on both banks; the three stone bridges (s = 350 / 1104 / 1858, ±44 × ±108 px) fully
walkable at their crossings and ending in water just past their short ends; `_move_entity` clamping to the walk
bounds and stopping / sliding along river banks without stalling when crossing bridges; the free 2D follow camera
(centred on the player inside the map, clamped to half a viewport at the world edges, menu pan staying inside the
blue-half showcase band, staying on the dead player, joystick walking in both axes without raising `shake`, while
menu sway and combat shake still work); and the basic-attack range circle timer / radius (`Data.hero_reach`) /
guards (sword tap, second-finger sword, `Space`, helpers and skills excluded, cleared on pause / end / death /
restart / autoplay). Prints `WORLD RESULT: PASS (0 failures)` and exits 0 on success (~1 s).

### Headless CRT tests

```bash
godot --headless --path . --script res://tests/crt.gd
```

Checks the default CRT overlay wiring: a `ColorRect` on `CanvasLayer` 10 above the world layer and below the HUD
layer 20, `mouse_filter = MOUSE_FILTER_IGNORE` so it never blocks touch or mouse controls, a `ShaderMaterial` using
`shaders/crt.gdshader` (a `canvas_item` shader with a single nearest screen-texture fetch, `virtual_height`
scanlines and no `TIME` flicker). It resizes the window through 16:9, 20:9 and 4:3 to confirm the overlay always
fills the logical viewport and the `virtual_height` uniform follows the logical viewport height (270 → 270 → 360),
keeping scanlines locked to the virtual art grid instead of physical device pixels. Prints
`CRT RESULT: PASS (0 failures)` and exits 0 on success (~1 s).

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

- This is a **prototype**: three lanes on one 2208×2208 map, three heroes, 3v3 only, no items/shop (gold is score
  only), no neutral monsters in the ten jungle camps or two boss pools (they are scenery / callouts), no ranked/meta
  progression, no audio, no settings screen, no save data.
- There is no hero-select screen yet: the menu shows the three heroes with their role and range readout and Bramble
  marked `YOU`; the other two are played by bots on both teams. Hero data is table-driven in `scripts/data.gd`, so
  swapping the player's hero or adding a selection screen is straightforward.
- Only three of the six roles (Marksman, Fighter, Mage) currently have playable heroes. Tank, Assassin and Support
  range bands are defined and tested in `Data.ROLE_RANGES`; the launch heroes' enhanced reach bands are encoded and
  validated in data and surfaced in the menu/debug UI as the reach budget for enhanced/ranged forms, passives and
  skills, not as separate transformation mechanics.
- Line skillshots and AoE zones damage heroes and minions, not structures; structures are destroyed by basic attacks
  (heroes, Infantry, Lancers, Cannons and Super Minions).
- Sprites are drawn with y-sorting; a hero standing at the same y as a structure's base can be partially hidden behind
  it.
- The game targets 60 FPS on phones; gameplay runs on a fixed 60 Hz accumulator tick (`SIM_DT = 1/60 s`, at most 6
  steps per frame, delta capped at 0.05 s) with seeded RNGs, so simulation is frame-rate independent and reproducible,
  and was tuned with 30 Hz autoplay steps.
- Everything here is original work: names, heroes, sprites, background, UI and font. No Pokémon, Mobile Legends or
  other third-party assets, names or trademarks are used. Godot Engine is MIT licensed.
