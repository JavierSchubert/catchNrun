# Working Packages — Open Topics

Open work remaining relative to `docs/` and the root `README.md`.

Use this file together with `checkpoints.README.md` to compare open topics against what is already implemented and to pick the next milestone.

---

## How to use

1. Read `checkpoints.README.md` for what is already Done / Partial.
2. Pick the next package below (suggested order at the bottom).
3. When a package lands, move its checklist items into checkpoints (or mark them Done here and mirror there).
4. Owning doc is authoritative for behavior details.

| Priority | Meaning |
| --- | --- |
| P0 | Needed for the next playable gameplay loop after the session skeleton |
| P1 | Completes core asymmetric combat / economy / build fantasy |
| P2 | Presentation, polish, and pipeline hardening |

---

## WP-01 — Health, combat, and elimination (P0)

**Owning docs:** `gameplay.README.md` §6, `controls.README.md` §5, `stats.README.md` §2, `project_architecture.README.md` (`src/combat/`, health components)

### Done (see CP-08 / CP-14)

- [x] Unit health component + synced current health
- [x] Right-click attack + chase into `attack_range` (red target flash)
- [x] Acquisition range vs attack range (melee)
- [x] Minimal melee attack path (instant swing, no hitbox scene yet)
- [x] Crit / lifesteal / defense hooks in `CombatDamage` (role defaults currently 0 for clear fights)
- [x] Health regeneration tick (Hunter has non-zero regen + damage delay; Runner still 0)
- [x] Runner / Hunter elimination when health ≤ 0
- [x] Dead Runners become observers (free camera + HUD)
- [x] Enter `Phase.ENDED` and resolve win / loss
- [x] Hunter bot seeks and attacks living Runners
- [x] Melee / health automated test scene
- [x] Attack-move (`A` + left click) with red ground marker
- [x] Plain RMB cancels attack / chain (move has priority over auto-attack while pathing)
- [x] Shift+RMB green move chain + Shift+A+LMB red attack-move chain (mixable; chain outranks in-range auto-attack)

### Still open

- [ ] Hitbox / hurtbox scenes for wind-up / projectile contact
- [ ] Ranged / magic attack execution paths
- [x] ~~Tune non-zero crit / lifesteal / defense for playtests~~ — superseded: crit / lifesteal / defense now come from Hunter items and skills (WP-32, CP-50), defense formula in CP-29. Further tuning: WP-36 / WP-37

### Depends on

- CP-04 movement (done)
- CP-05 stat calculation (done)

### Blocked by / unlocks

- Unlocks Hunter damage-based crystal income (WP-03)
- Unlocks tower offensive behavior (WP-02)

---

## WP-02 — Construction and structures (P0)

**Owning docs:** `construction.README.md`, `building.README.md`, `gameplay.README.md` §3–§4, `project_architecture.README.md` (`src/buildings/`, `src/construction/`)

### Done (see CP-11 / CP-15)

- [x] Grid-based placement rules documented (`building.README.md`)
- [x] Physics layers: world / obstacle / unit / building / destructible / item
- [x] `BuildGrid` + `PlacementValidator` + footprint hitbox `Building`
- [x] Interactive grid test scene + headless footprint logic test
- [x] Match-integrated placement mode (bottom-right build UI → ghost → place in game)
- [x] Crystal Mine / Wall / Tower scenes (one shared `Building` script, data-driven `BuildingDef`)
- [x] Wall (and every structure) blocks unit movement (`Unit` collision mask)
- [x] Structure health and destruction (`HealthComponent`; Hunter melee also damages buildings)
- [x] Structure upgrades driven by configuration (health / cost / build-time / mine output / tower damage all scale with level via `BuildingDef`)
- [x] Server-authoritative build / upgrade / destroy transactions (`ConstructionManager`)
- [x] Runner can destroy their own structures from the build UI

### Open

- [x] ~~Navigation path recalculation when walls appear / disappear (WP-19)~~ — superseded by **WP-26** (straight first, detour only when needed)

### Depends on

- Economy spend validation — landed together with this package (WP-03 starting-balance subset)
- Health / combat for structure destruction and tower attacks (WP-01) — done

---

## WP-03 — Economy and Hunter shop (P0 / P1)

**Owning docs:** `economy.README.md`, `gameplay.README.md` economy sections, `stats.README.md` (shop applies modifiers)

### Done (Runner side — see CP-15)

- [x] Crystal resource owned by authoritative match / player state (`GameManager.players[].crystals`, host-validated spend/grant)
- [x] Crystal Mine generation interval and `2^(level - 1)` output through level 12
- [x] Configurable mine / wall / tower costs and upgrade costs (`BuildingDef` resources; UI only displays them)
- [x] Runner spending: mine / wall / tower build and upgrades
- [x] Centralized economy config resource (`src/economy/economy_config.gd` + per-structure `BuildingDef`)
- [x] Crystal economy automated tests (`tests/construction/building_economy_test.gd`)

### Done (Hunter damage income — see CP-16 / CP-23)

- [x] Hunter crystals from damage dealt (`hunter_crystals_per_damage` via `GameManager.award_damage_crystals`)

### Done (Hunter Item Shop — see CP-24)

- [x] Central Item Shop entity + RMB open (Hunter and Runner)
- [x] Hunter Shop purchases applying `StatModifier`s (catalog buy + 100% Crystal refund sell)

### Open (Hunter side — remaining)

- [ ] Hunter passive income from Hunter Shop / base (lower than developed mines) — not part of the progression rework (Hunter earns 0.05 / damage + structure bounty, CP-50 / CP-51); decide in WP-36 whether it is still wanted
- [ ] Runner shop catalog (Runners can open shop; buy list empty in v1)

### Depends on

- Stats modifiers already exist (CP-05)
- Damage pipeline (WP-01) for damage income
- Structures (WP-02) for mine generation and build spend — done (CP-15)

---

## WP-04 — Selection, camera, and cursors (P0 / P1)

**Owning docs:** `controls.README.md`, `selection_panel.README.md`, `ui_audio.README.md`

### Done (see CP-09 / CP-10 / CP-12 / CP-14)

- [x] Edge-scrolling camera (normalized diagonals)
- [x] Edge-scroll exports tuned (`camera_speed` 1600, `edge_margin` 48)
- [x] Middle-mouse camera drag pan
- [x] `C` centers camera on controlled character (while alive) — superseded: `F` since CP-26, `C` no longer moves the camera
- [x] Observer keeps free camera after death
- [x] Camera overscroll padding (`bound_padding`, zoom-aware) so map corners stay inset
- [x] No edge-scroll while cursor is over blocking UI; no auto-recenter on eliminations
- [x] Left-click selection of clickable entities (hover + selected circles, ownership colors)
- [x] Clear selection on empty world click
- [x] Drag-box multi-candidate selection with priority (own → player figures → NPC; else random)
- [x] Selectable vs controllable: only own control group accepts move/attack commands
- [x] Selection system in `src/selection/` (state + circles)
- [x] Selection Panel HUD: fixed-size strip, combat stats grid, health bar + regen (context actions later)
- [x] `C` always centers on own unit regardless of selection — superseded by `F` (CP-26)
- [x] Persistent settings dock + Music/SFX buses + playlist (CP-12)
- [x] Blue move / red attack click markers; green/red shift-click chain visuals

### Still open

- [ ] Clickable vs attackable capability separation (groups / components) beyond unit methods
- [ ] Context-sensitive cursors (move / attack / invalid / attack-move)
- [ ] Context Action Panel (build, upgrade, …) without hard-coding every instance
- [ ] Capability-driven actions for structures / shop hooks
- [ ] Team / ownership rules for what actions and info are shown in the panel

### Depends on

- Units / structures existing to select (WP-02 for buildings)
- Economy / construction for upgrade / build actions (WP-02, WP-03)

### Notes

- Match camera: `game/camera/match_camera.gd` (`bound_padding` default 360; MMB drag; edge-scroll exports). HUD: phase status, selection strip, minimap. UI/audio: `docs/ui_audio.README.md`.

---

## WP-05 — Vision, fog of war, and minimap (P1)

**Owning docs:** `gameplay.README.md` §7, `minimap.README.md`, `vision.README.md`

### Done (partial, pre-FoW — see CP-10 / CP-14)

- [x] Live minimap with map asset + unit pixels (own green / runners blue / hunter red)
- [x] Relative world→minimap position mapping
- [x] Minimap color rules documented in `minimap.README.md` §2.1
- [x] Camera frustum outline on minimap
- [x] Minimap LMB recenters camera
- [x] Minimap RMB move / Shift+RMB green chain / A+LMB attack-move / Shift+A+LMB red attack-chain

### Open

- [x] Author `docs/vision.README.md`
- [x] Team vision ranges and fog-of-war state (`RoleConfig.vision_range`, `BuildingDef.vision_range`, shared per team)
- [x] Vision states: Unexplored / Currently Visible / Previously Seen
- [x] Last-known structure information (structures only; units are intentionally never remembered)
- [x] `src/vision/` implementation (`VisionSystem`, `VisionKnowledge`, fog overlay, entity presenter, last-known ghost layer)
- [x] Minimap presentation from known information only (fog, hidden enemy units, last-known structure ghosts)
- [ ] Configurable structure icons on minimap (structures are footprint-colored rects today; no configurable icons)
- [x] Separate Runner vs Hunter knowledge (switching the viewing team discards the old team's knowledge)
- [x] Moving units do not leak live positions outside vision
- [x] Vision test coverage: `tests/vision/vision_test.tscn` (headless; runner `scripts/test/vision_test.ps1`). Covers the `VisionSystem` API that the minimap and ghost layer draw from. Minimap pixel drawing itself is not asserted. Runs in `integration_test.cmd` since CP-34 (green)

### Depends on

- World entities and structures (WP-02)
- Selection / HUD shell useful but not strictly required first

---

## WP-06 — Sandbox and bot depth (P1)

**Owning docs:** `project_architecture.README.md` §8–§9, `instructions.README.md` §4

### Done

- [x] Sandbox action bar: host / bots / quick-start / continue / skip prep / reset
- [x] Skip runner preparation (host)
- [x] Reset match to lobby (host + offline; deferred scene open; null-safe multiplayer teardown)
- [x] Bottom-right scrollable GameLog panel
- [x] Open lobby / role selection / game scenes alone (Tests panel)
- [x] Bot client connect / vote / spawn / move; Hunter bot chase+attack

### Open

- [ ] Spawn units and structures from sandbox
- [ ] Modify crystals and stats at runtime
- [ ] Apply damage / healing; destroy selected entities
- [ ] Change structure levels at runtime
- [ ] Toggle fog of war / reveal map / test vision ranges
- [ ] Bot build behaviors for multiplayer coverage
- [ ] Component / combat / shop / building test scenes listed in architecture

### Depends on

- Features under test from WP-01 … WP-05

---

## WP-07 — Repository layout and cleanup (P2)

**Owning docs:** `project_architecture.README.md` §3–§5

### Done

- [x] `src/` folders landed with features: `components/health`, `buildings`, `combat`, `construction`, `selection` (+ `fx`, `logging`, `navigation`, `stats`, `units`, `match`, `economy`, `vision`, `shop`, `skills`, `progression`)
- [x] HUD folders under `ui/hud/`: `selection_panel`, `minimap`, `health_bar`, `resource_bar`, `building_panel`, `item_shop_panel`
- [x] Dedicated camera module: `game/camera/match_camera.gd`
- [x] GodotSteam / unused Steam paths removed (ENet-only)
- [x] Empty legacy shells removed (`addons/`, root `components/`, `common/`, `data/`, `entities/`, `game/player/`, `game/arena/`, empty test shells)
- [x] Unused WASD / attack input map leftovers removed

### Open

- [ ] Create remaining `src/` folders as features land: `inventory`, `items`
- [ ] HUD folders still missing: `stats` (if needed beyond selection panel)
- [x] ~~Real `game/arena/`~~ — dropped: maps live in `game/maps/` (WP-38 moves the Volcano map to `game/maps/volcano_map/`)
- [ ] Keep scenes + primary scripts co-located per feature (ongoing)
- [ ] Optional later: prune large orphan asset packs (colored building sets, unused tile pipelines) — the tilemap pipeline of the old arena goes away in WP-38 A

---

## WP-08 — Build, export, and CI pipeline (P2)

**Owning docs:** `project_architecture.README.md` §10–§11

### Open

- [ ] Pin / verify Godot 4.7.2 stable consistently in CI docs or scripts
- [ ] `scripts/export/export.sh` (or Windows-equivalent) for automated export
- [x] Fill Web export path in `export_presets.cfg`; produce `build/web/` (`export_path="build/web/index.html"`, Web export + serve check in `integration_test.cmd`, CP-34)
- [ ] CI: checkout → verify Godot → import → validate → unit tests → multiplayer smoke → web export → artifacts — the local part exists as `integration_test.cmd` (CP-34); a hosted CI is still missing
- [x] Keep generated builds out of source control (`build/*` in `.gitignore`)

### Notes

- Local PowerShell test runners already exist under `scripts/test/`.

---

## WP-09 — Floating hit / heal number indicators (P1)

**Owning docs:** `controls.README.md` (feedback), `ui_audio.README.md`, `stats.README.md` (damage / crit / lifesteal / regen)

Combat and regen feedback as rising world-space numbers that spawn near the entity whose health changed. Landed with CP-18 / WP-18 (code-reviewed; editor open).

### Done (see CP-18)

- [x] Shared FX class `FloatingNumber` (`src/fx/floating_number.gd`) — MoveClickMarker-style API (`spawn` / `spawn_on`), not an autoload
- [x] Spawn at a **random offset around the affected entity** (damage on the target that was hit; lifesteal / regen on the unit that gained HP)
- [x] Numbers rise upward and fade out after spawn
- [x] Color map:
  - normal hit damage → **white** (`Kind.DAMAGE`)
  - crit hit damage → **yellow** (`Kind.CRIT`)
  - lifesteal amount → **green** (`Kind.LIFESTEAL`)
  - HP regen tick → **green** (`Kind.REGEN`; batched when gained ≥ 1)
- [x] Wired into melee resolve (unit + building), lifesteal, regen, and tower projectile impact
- [x] Local-only presentation (same pattern as `MoveClickMarker`) without breaking multiplayer sync

### Open

- (none for the scoped checklist — further polish / DOT sources can reuse `FloatingNumber.spawn`)

### Depends on

- Existing melee + regen pipeline (WP-01 / CP-08); building melee polish (WP-18)

### Notes

- Chosen default: one `FloatingNumber.spawn(parent, world_pos, value, kind)` / `spawn_on(node, …)` entry point (mirrors `MoveClickMarker`), not a separate autoload factory.

---

## WP-10 — In-game chat (P1)

**Owning docs:** `ui_audio.README.md`, `project_architecture.README.md` (HUD / networking)

### Open

- [ ] Match HUD chat panel (send + receive)
- [ ] Host-authoritative (or reliable RPC) message broadcast to all peers
- [ ] Enter / Esc focus rules so chat typing does not steal move / camera / attack input
- [ ] Optional: team vs all channel (Runner team / Hunter / everyone)
- [ ] Persist a short scrollable history for the current match only
- [ ] Basic mute / filter hooks (placeholder OK)

### Depends on

- Existing ENet session + match HUD shell (CP-02 / CP-10 / CP-13)

---

## WP-11 — Hunter animated weapon on hit (P1)

**Owning docs:** `gameplay.README.md`, unit presentation / combat feedback

### Open

- [x] Hunter weapon (or swing) visual attached to the Hunter unit
- [x] Play a short attack animation when a melee swing connects — chosen: when the swing starts (CP-31, `gameplay.README.md` §5.1)
- [x] Animation does not change damage timing / server authority (cosmetic only unless later synced)
- [x] Placeholder art OK; keep sprite / AnimationPlayer (or AnimatedSprite) co-located with Hunter scene
- [ ] Optional: subtle impact FX on the target when the hit lands

### Depends on

- Melee swing path (WP-01); benefits from hit indicators (WP-09) for combined feedback

---

## WP-12 — DRY / redundancy cleanup without behavior changes (P2)

**Owning docs:** `project_architecture.README.md`, `instructions.README.md` (keep gameplay logic outside UI)

Audit and refactor duplicated code so the game **behaves identically** after cleanup.

### Done (safe pass — Option A)

- [x] Inventory of high-value redundant paths (selection lookup, minimap issue wrappers, local unit scan, HUD `_process`)
- [x] Extract `SelectionQueries` for manager / controllable / peer unit / issue_* helpers
- [x] Route minimap + armed A-click + HUD panels through `SelectionQueries` (behavior-identical)
- [x] Tighten idle `_process` (shop gated; seek/upgrade role early-out; icon fallback caches)

### Open

- [ ] Review combat tick / chain resume / attack-move resume for repeated “resume path” patterns
- [ ] Review sandbox / GameLog / scene transition reset paths for duplicated lobby reset logic
- [ ] No intentional gameplay changes; verify with existing headless tests + manual smoke (move, attack, chain, minimap, reset)
- [ ] Document any extracted helpers in architecture notes if they become shared modules

### Depends on

- Stable CP-14 control/combat UX (do not refactor mid-feature)

### Notes

- Goal is DRY and clarity, **not** rewrites. Prefer small extractions over large redesigns.

---

## WP-13 — World health bar, name, and level rhombus (P1)

**Owning docs:** `selection_panel.README.md` (world vs HUD), `ui_audio.README.md`, unit presentation

Over-unit HUD chrome for living players.

### Open

- [ ] Make the world-space health bar **larger** than the current thin bar
- [ ] **Center** the health bar horizontally over the player sprite
- [ ] **Center** the player name label over the player (aligned with the bar / sprite)
- [ ] Place a **rhombus (diamond)** immediately to the **left** of the health bar showing the **player level**
- [ ] Health bar **vertical tick lines**: one thin vertical line per HP of max health (e.g. 1000 max HP → 1000 thin lines across the bar). If that is too dense for performance/readability, fall back to a tick every 100 HP and document the choice
- [ ] Keep offsets stable across Runner / Hunter sprite sizes (or derive from sprite bounds)
- [ ] Preserve existing health sync / elimination behavior (presentation-only unless layout requires minor node tweaks)

### Depends on

- Existing `HealthBar` + unit `NameLabel` (CP-03 / CP-08)
- Player level state (WP-14) for the rhombus number

---

## WP-14 — Player XP and levels (P1)

**Owning docs:** `stats.README.md`, `gameplay.README.md`, `selection_panel.README.md`

Per-player experience and leveling with selection-panel feedback.

### Done (see CP-19; presentation polish also CP-10 / CP-20)

- [x] Authoritative unit **level** + **XP** (`Unit.level` / `Unit.xp`, MultiplayerSynchronizer)
- [x] XP curve via `XpProgress` (`BASE_XP * GROWTH^(level-1)`; each level costs more)
- [x] Grant XP: Hunter melee damage dealt (units + buildings), 1 XP per applied damage
- [x] Selection panel: matching-thickness grey double frame + dark band; violet fill counterclockwise from 12 o'clock; overlapping level badge
- [x] Stats column spaced right of portrait; **no** “Lv N” beside the health bar (badge only)
- [x] Runners fixed at level 1 with full violet ring; buildings show structure level, empty XP band
- [x] Empty selection: grey frame only (no fill / badge)
- [x] Sandbox **XP +50** button (Hunter only)
- [x] Docs + offline `tools/test/test_wp14_xp.py`

### Done (see CP-21)

- [x] Level-up applies agreed rewards (`HunterUpgradeProgression` → `StatModifier`)

### Still open

- [x] Headless verification in Godot (integration test since CP-34); a real match → WP-37

### Depends on

- Selection panel portrait ring (CP-10); stats modifiers (CP-05) if level-ups grant stats

### Notes

- Prefer a small `XpProgress` / level helper (curve + fill 0–1) so HUD and future widgets stay DRY.
- World-space level rhombus beside the health bar is tracked under WP-13.

---

## WP-15 — Skins, shaders, and movement animations (P1)

**Owning docs:** `gameplay.README.md`, unit presentation, `ui_audio.README.md` (optional SFX hooks)

Player visual customization and locomotion polish.

### Open

- [ ] Skin system for Runner / Hunter (swap textures / materials / palette without breaking selection / minimap / combat)
- [ ] Shader-based skin variants (e.g. outline, tint, glow, team accent) driven by skin config resources
- [ ] Movement animations: idle / walk (and optional run) driven by velocity / move orders
- [ ] Animation does not change server movement authority (cosmetic / client presentation; sync only if needed later)
- [ ] Keep skin + animation assets co-located with unit scenes; document how to add a new skin
- [ ] Selection circle, health bar, name, and level rhombus stay correctly aligned when skins / anims change bounds

### Depends on

- Shared Unit / Runner / Hunter scenes (CP-03 / CP-04)
- Benefits from WP-13 layout once world chrome is resized/centered

---

## WP-16 — Crystal economy rebalance, Tower projectiles, Wall shield, Runner repair (P0 / P1)

**Owning docs:** `economy.README.md`, `construction.README.md`, `building.README.md`, `controls.README.md`, `stats.README.md`

Follow-up to CP-15, which shipped construction with placeholder balance (1,000,000 starting Crystals) and no Hunter income, no real tower attack, and no Wall mechanic beyond HP. Started 2026-11-26.

> **Verification status: nothing in this package has been executed.** Godot is not installed on the dev machine by choice, so every item below was implemented and checked **by code review only**. A `[x]` means "written and reviewed", *not* "ran green". The whole package needs one pass in the editor before it can be called done.

### How to pick this package up

Everything needed to continue is in this section plus the files it names — no external plan document is required.

**Environment:** Godot is **not installed on the dev machine, by choice — do not install it.** Verify by reading code. Nobody can compile-check, so be exact with GDScript syntax, Godot 4 API names, and `.tscn` / `.tres` format. Work one package at a time: one agent implements, a **second, independent agent reviews** before the next package starts (A and B were done this way; it caught three defects that would each have detonated later).

**Hard invariants — breaking any of these is silent, not loud:**

- `Building` with `def == null` is a supported legacy path (`tests/construction/building_grid_playground.tscn` places footprint-only buildings with no health / stats / economy). Nothing may assume `def != null`.
- `StatBlock.Stat` is **append-only**. Inserting a value silently rewrites every serialized `.tres`.
- `load_steps` in a `[gd_scene]` header must equal `[ext_resource]` + `[sub_resource]` count **+ 1**.
- Any node a script reaches via `%Name` needs `unique_name_in_owner = true`, or `@onready` resolves to null at runtime.
- `BuildingPanel.is_armed()` and the `"building_ui"` group are called by `unit.gd` and `selection_manager.gd` — that contract must not change.
- `HealthComponent.setup(0.0)` yields `_alive = false` **without** emitting `died` → an invulnerable, un-targetable, never-removed entity. Never feed a possibly-zero max health into it.
- Host-authoritative throughout: gate state changes on `multiplayer.is_server()`; clients send intent via RPC. Offline play uses `OfflineMultiplayerPeer`, where the local peer *counts as* the server.
- UI presents state and forwards intent only. Gameplay rules live in managers; balance lives in `.tres` (root `README.md`, "Implementation Principle").

**Reuse instead of rewriting:** `HealthComponent` · `StatSheet` / `StatModifier` / `StatIcons` · `AttackController` · `CombatDamage` · `MoveClickMarker` (local-only click feedback) · `BuildGrid` / `PlacementValidator` · the request → RPC → `_server_*` pattern in `ConstructionManager` · the `_check` / `_near` + `print("PASS: …")` + `get_tree().quit(code)` convention in `tests/construction/building_economy_test.gd` and its `scripts/test/*.ps1` runner.

**Balance source of truth:** section A below, the three `src/buildings/defs/*.tres`, `balance/rules/economy.tres` and `balance/skills/repair.tres`. The `docs/` files were brought up to date in E; if they ever disagree with the resources, the resources win.

### A — Economy and data foundation — landed, reviewed

- [x] `starting_crystals = 20`, new `hunter_crystals_per_damage = 0.2` (`src/economy/economy_config.*`)
- [x] Costs Lv1 Mine 16 / Wall 8 / Tower 24, growth ×1.8; max level Mine 11, Wall 20, Tower 20
- [x] Mine output `2 * 2^(level-1)`, 2 → 2048, capped at Lv 11
- [x] Wall shield data: unlock Lv 15, base / growth / recharge delay / recharge rate
- [x] Tower stat-path data + `BuildingDef.TowerPath` enum + `tower_base_stats` StatBlock
- [x] `max_build_seconds` cap (only binds for the Tower, from Lv 17)
- [x] `StatBlock.Stat.ATTACK_RANGE` appended (never inserted) + `StatIcons` mapping
- [x] `CombatDamage.resolve_ranged()` next to an unchanged `resolve_melee()`
- [x] `GameManager.award_damage_crystals()` + coalesced 4 Hz roster broadcast (mine ticks and Hunter hits no longer fire a reliable full-roster RPC each time)
- [x] Headless assertions updated to the new numbers (`tests/construction/building_economy_test.gd`)

### B — Crystal HUD and build-panel restructure — landed, reviewed

- [x] `ui/hud/resource_bar/` top-center, visible to **both** roles, with `+X/s` mine income
- [x] `BuildingIcons.crystal_icon()` (runtime-drawn, no art dependency, headless-safe)
- [x] Build panel 260×224 → 300×340: `CrystalsLabel` removed, per-structure detail line, "Max level" state, 2×2 tower pick grid staged
- [x] Interactive harness `tests/construction/building_system_playground.tscn` shows the bar without the lobby flow
- [x] Income readout counts a mine that is mid-upgrade (it keeps producing in `State.UPGRADING`)

### C — Tower stats, projectiles, upgrade picks — landed, reviewed

- [x] Tower migrated onto `StatSheet` / `CombatDamage.resolve_ranged`
- [x] `src/combat/projectile.{gd,tscn}` using `assets/sprites/items/projectiles/projectile_lvl1.png`
- [x] Replicated `tower_picks`, one of 4 paths per upgrade, host-validated in `ConstructionManager`
- [x] Four pick buttons wired in the build panel
- [x] Headless `tests/combat/tower_projectile_test.*` + `scripts/test/tower_projectile_test.ps1`
- [x] **Independent feature review of C** — no blockers. Fixed from it:
  - a pick is now *queued* (`Building.queue_tower_pick`) and applied in `_complete_construction()` together with the level and HP, instead of instantly at upgrade start (which also let a tower hold more picks than levels mid-upgrade)
  - `_server_upgrade` now runs `_can_build()` (role / eliminated / phase), like `_server_build` — previously an eliminated Runner or a peer in `Phase.ENDED` could still buy upgrades
  - test: the "another peer cannot upgrade" check could never fail (it asserted the owner's balance; peer 2 is not in the roster) — now asserts state / pending pick / level
  - test: tower balance pinned as literals (18 dmg, 1.0 atk/s, 280 range, ×1.5 crit, pick increments, 650 px/s), plus one end-to-end `_tick_tower` → projectile → Hunter HP check
  - `push_warning` when a tower def has no `tower_base_stats` (it would silently never fire)
  - build panel shows "Upgrading to Lv N…" instead of the stale cost line while an upgrade runs
- [x] Interactive `tests/construction/tower_combat_playground.tscn` — it did exist (the earlier "dropped" note was wrong); reviewed as usable. Pick buttons now disable during an upgrade; patrol widened to 1100 px so the dummy still leaves range after many Range picks

### D — Wall shield and Runner `repair` skill — landed, reviewed

- [x] `src/components/shield/shield_component.gd` (mirrors `HealthComponent`'s shape, but has no alive / `died` state — a max of 0.0 is the normal "no shield" value, so the `setup(0.0)` trap does not exist here)
- [x] `Building.apply_damage()` as the single structure damage entry point: shield first, then health, returns applied (shield + health). The Hunter melee site in `unit.gd` is the only caller; nothing else writes structure HP directly
- [x] Replicate `sync_current_shield` / `max_shield`; `ShieldBar` (instance of `health_bar.tscn`, blue fill override) above the health bar in `building.tscn`, hidden while `max_shield == 0`
- [x] **Hunter Crystal income wired** at both melee sites in `unit.gd` (vs Runners *and* vs structures), paid on applied damage
- [x] `src/skills/skill_def.gd` + `balance/skills/repair.tres`; rules in `src/skills/repair_skill.gd` (`RepairSkill.can_repair` / `in_range` / `approach_point`), shared by the click, the RPC and the tests
- [x] Runner RMB on an own finished, damaged structure → walk into range, heal `value_per_second`; green `MoveClickMarker.REPAIR_COLOR`. RMB precedence: enemy → repairable own structure → ground move. Every other command (move, chain, attack, attack-move, death, phase lock) cancels the channel; it also ends by itself at full HP
- [x] Host validation: Runner role, owner match, alive, damaged, not `UNDER_CONSTRUCTION` (upgrading structures *can* be repaired)
- [x] Interactive `tests/construction/wall_repair_playground.tscn` (Lv 1 + Lv 15 wall, damage button, repairing Runner)
- [x] Headless `tests/skills/repair_skill_test.*` + `scripts/test/repair_skill_test.ps1`
- [x] **Independent feature review of D** — no blockers. Fixed from it:
  - RMB precedence: a nearby Hunter swallowed the Runner's repair click (Runners cannot attack, so "enemy beats structure" now only applies to a unit that can attack)
  - harness: the damage button killed the Lv 1 wall in one press — now 20 % of each wall's HP + shield; destroyed walls are pruned by index (no freed instance in a typed loop)
  - `is_damaged()` ignores float residue (`DAMAGED_EPSILON`) so a visibly full wall after a level-up is not "damaged"
  - a host-rejected repair now falls back to a move toward the structure instead of silently keeping the previous order
  - repair re-aims every 0.5 s while out of reach, order or not (a straight-line order blocked by another structure never finishes)
  - Crystal income is guarded by the Hunter role at both call sites
- [x] ~~**First run needs an import:**~~ obsolete: `integration_test.cmd` imports first (CP-34). there is no `.godot/` cache, so `ShieldComponent` / `SkillDef` / `RepairSkill` are not in the global class cache yet. Run `godot --headless --import` (or open the editor once) before the `scripts/test/*.ps1` runners
- [ ] Known, pre-existing: on clients `Building._ready()` runs `_begin_construction(1)` and resets level / state / health / shield for one frame until the next sync (replication mode ALWAYS re-sends them). Harmless flicker; skip it on clients if it ever shows

### E — Match integration and documentation — docs done, **editor run open**

Static checks already done without Godot (2026-11-26): all `.gd` files parse with `gdtoolkit`'s `gdparse`; a scene/resource validator found no `load_steps` / id / path / `%Name` problem in any WP-16 file; a Python port of the shield / repair / cost / pick logic, fed from the real `.tres`, reproduces every numeric expectation of the headless tests. None of this replaces running Godot.

- [ ] Confirm the restructured HUD in the real match flow (sandbox quick-start 1 Hunter + 2 Runners, skip prep) → covered by WP-37
- [x] Run every `scripts/test/*.ps1` runner + `smoke_test.ps1` (`integration_test.cmd`, CP-34)
- [x] `economy.README.md` — de-duplicated (§1–§5 appeared twice); mine table 2 → 2048 (Lv 1–11), starting Crystals 20, cost table, `hunter_crystals_per_damage = 0.2`, shield / tower-pick summary. Section numbers kept, so the code's §2.1 / §3.1 / §5 citations still resolve
- [x] `construction.README.md` — tower projectile + upgrade paths (§5), wall shield (§4), `apply_damage` + repair (§6, §6.2; voluntary destroy §6.1 added in WP-17)
- [x] `controls.README.md` — RMB on own structure = repair (§1.2)
- [x] `stats.README.md` — `attack_speed` / `ATTACK_RANGE` rows, append-only rule, towers consume `StatSheet`
- [x] `building.README.md` — shield + projectile notes (§6)
- [x] `tasks/checkpoints.README.md` — CP-16 changelog row + section; CP-15's balance marked superseded

### Open decisions for the user — not bugs, judgement calls

- [x] ~~**Late-level costs are unreachable by construction.**~~ superseded: per-level tables + curves in WP-33 (CP-51). ×1.8 over 20 levels puts Wall Lv 20 at ~566k and Tower Lv 20 at ~1.7M Crystals; cumulative ~1.27M / ~3.82M. A maxed mine pays 1024/s and mine output caps at Lv 11 while costs keep compounding, so levels past ~15 cannot be reached in a realistic match. Faithful to the confirmed ×1.8 decision — change `cost_growth` in the three `.tres` if that is not the intent.
- [x] ~~**Build panel vertical margin is ~2px**~~ superseded by the WP-21 panel rework (CP-27). in the worst case (Tower below max level selected *while* a structure is armed): ~322px of content in 324px. Inside the reviewer's font-metric error bar. Fix = panel height 340 → 364 plus the two instance offsets in `hud.tscn` and `building_system_playground.tscn`.
- [x] ~~**Build-button row overflows horizontally**~~ fixed in WP-21 A (CP-27). (~418px of buttons in 280px) because of the 48px icon + `"Crystal Mine"`. Pre-existing, not a WP-16 regression.
- [ ] **`StatBlock.attack_range` duplicates `RoleConfig.attack_range`.** Units report `ATTACK_RANGE = 0.0` through their sheet while `RoleConfig` holds the real 70.0 / 64.0. Harmless today (the selection panel's stat grid is fixed and does not show it), a trap once anything enumerates it.
- [ ] **`ATTACK_RANGE` and `RANGED_DAMAGE` render the same icon.** `assets/sprites/stats/attack_range2.png` exists if a distinct one is wanted.
- [x] ~~**Hunter melee vs structures bypasses `CombatDamage`**~~ fixed in WP-23 (`resolve_melee_vs_structure`, CP-29). (pre-existing since CP-15): `_perform_melee_on_building` rolls crit inline and structures have no defense. Harmless today; route it through `CombatDamage` if structures ever get defense.
- [ ] **Repair numbers are placeholders chosen in D, not confirmed** (Repair Efficiency research since CP-45; calibrate in WP-36 / WP-37). `repair_def.tres`: `value_per_second = 20`, `cast_range = 48` px beyond the structure's hit radius. For scale: a Lv 1 wall (250 HP) refills in ~12 s, a Lv 15 wall (~2.5k HP) in ~2 min. Repair is free (no Crystal cost), stacks across several Runners, and restores HP only — the shield recharges on its own.
- [x] ~~**Hunter income counts shield damage — and that is farmable.**~~ superseded: 0.05 Crystals / damage (CP-50) + structure bounty (CP-51); the remaining farm question is in WP-36 / WP-28. `apply_damage()` returns shield + health, and the 0.2 Crystals/damage is paid on that total; Hunter lifesteal also triggers on shield hits. A Lv 15 shield refills for free (45/s after 6 s), so a Hunter can earn ~180 Crystals per drain cycle without ever threatening the wall; repaired HP can be farmed the same way. If hitting a shield should pay less (or nothing), change it at the `award_damage_crystals` call in `_perform_melee_on_building`.

### Depends on

- CP-15 construction + economy scaffold (done)
- Stats modifiers (CP-05) for the tower paths and any future skill effects

---

## WP-17 — HUD overhaul: HudMode, building selection, Runner A-destroy (P1)

**Owning docs:** `controls.README.md`, `selection_panel.README.md`, `construction.README.md`, `ui_audio.README.md`, `project_architecture.README.md`

Follow-up to CP-15 / CP-16: keep the three-corner match HUD layout, gate build vs manage UI through a shared `HudMode`, give structures selection chrome and SelectionPanel info, and let Runners A-click destroy their own buildings. Started 2026-11-26.

> **Verification status: code-reviewed only — not run in Godot.** Godot is not installed on the dev machine by choice. A `[x]` means "written and reviewed", *not* "ran green". Package E (editor / match smoke) stays open.

### How to pick this package up

Everything needed is in this section plus the files it names — no external plan document is required.

**Environment:** Godot is **not installed on the dev machine, by choice — do not install it.** Verify by reading code. Be exact with GDScript syntax, Godot 4 API names, and `.tscn` / `.tres` format.

**Hard invariants — breaking any of these is silent, not loud:**

- `HudMode` mutual exclusion: build placement buttons only in `UNIT_BUILD`; Upgrade / Destroy / tower picks only in `BUILDING_MANAGE`. Never show both at once.
- `BuildingPanel.is_armed()` and the `"building_ui"` group are called by `unit.gd` and `selection_manager.gd` — that contract must not change.
- `Building` with `def == null` is a supported legacy path (`tests/construction/building_grid_playground.tscn` places footprint-only buildings). Nothing may assume `def != null` (HudMode / SelectionPanel treat those as non-manageable / generic).
- Do **not** install Godot to "verify". Static review and evidence paths only until an editor pass is explicitly requested.

**Reuse instead of rewriting:** `StatIcons` · `BuildingIcons` (incl. `crystal_icon()`) · `SelectionCircle` · `SelectionResolver` · `ConstructionManager.request_destroy` / `_server_*` · `ui/hud/widgets/stat_icon_row.tscn` for shared icon+label rows.

### A — Chrome and building selection visuals — landed, reviewed

- [x] Layout stays: minimap bottom-left, SelectionPanel bottom-center, BuildingPanel bottom-right (`game/match/hud.tscn`)
- [x] Building panel size ~300×360 (`ui/hud/building_panel/building_panel.tscn`)
- [x] Building has `SelectionCircle` + `set_selection_hover` / selected / `refresh_selection_visual`
- [x] `SelectionResolver` treats `is_own(local)` as OWN tier (owned structures compete with own unit for priority)
- [x] SelectionPanel building view: portrait via `BuildingIcons`, HP bar, kind-specific stats with `StatIcons` / `BuildingIcons.crystal_icon`, level
- [x] Shared widget `ui/hud/widgets/stat_icon_row.tscn` for wall/mine upgrade rows and building detail lines
- [x] Stat icons recycled on wall/mine upgrade button captions and building detail rows

### B — HudMode gating — landed, reviewed

- [x] `src/hud/hud_mode.gd`: `UNIT_BUILD` only when local controllable unit selected; `BUILDING_MANAGE` only when owned `Building` selected (`def != null`)
- [x] BuildingPanel wires mode via `HudMode.resolve` — placement arming only in `UNIT_BUILD`; Upgrade / Destroy / tower picks only in `BUILDING_MANAGE`
- [x] Mutual exclusion enforced in panel refresh (build buttons vs manage actions never both live)

### C — Destroy + Runner A-click — landed, reviewed

- [x] BuildingPanel Destroy → `ConstructionManager.request_destroy`
- [x] `_server_destroy` also runs `_can_build` (role / eliminated / phase), like build / upgrade
- [x] `Building._exit_tree` → `SelectionManager.notify_entity_removed` → clear selection + auto-select local unit
- [x] Runner `A` arms even with melee 0; `A`+LMB on own building → `request_destroy` (not combat) via `HudMode.can_runner_a_destroy`
- [x] Hunter A-move combat unchanged; Hunter RMB can target buildings via `_request_attack_building`

### D — Documentation — landed

- [x] `tasks/working_packages.README.md` — this WP-17 section; Milestone C mentions WP-17
- [x] `tasks/checkpoints.README.md` — CP-17 changelog + evidence table
- [x] `docs/controls.README.md` — Runner A-destroy, building selection circles / OWN tier, Hunter RMB on structures
- [x] `docs/selection_panel.README.md` — building view; upgrades/destroy stay on BuildingPanel
- [x] `docs/construction.README.md` — build UI gating + Runner A-destroy path
- [x] `docs/ui_audio.README.md` / `docs/project_architecture.README.md` — panel size, HudMode, `stat_icon_row`, ui_kit note

### E — Verify without Godot — editor run open

- [x] Static / code review of A–C (HudMode mutual exclusion, destroy path, selection chrome, panel wiring)
- [x] Offline Python mirror + structural checks: `python tools/test/test_hud_wp17.py` (HudMode rules, hud.tscn anchors, `%Name` wiring, icon assets, helper scenes)
- [x] `gdparse` on touched `.gd` files; independent DRY review (SelectionPanel icon leak fix, `StatIcons.short_number`, `BuildingIcons.icon_for_def`)
- [x] Helper scenes: `tests/hud/hud_layout_preview.tscn`; `ui_kit` instances BuildingPanel + `stat_icon_row`
- [ ] Confirm match HUD in the editor (sandbox quick-start, select unit → build buttons; select own building → Upgrade/Destroy; A+LMB destroy; Hunter RMB on structure) → covered by WP-37
- [x] Run relevant `scripts/test/*.ps1` runners (`integration_test.cmd`, CP-34)

### Depends on

- CP-15 match-integrated construction + build UI (done)
- CP-16 crystal HUD / build-panel restructure / tower picks / repair (done; editor pass still open)

---

## WP-18 — Hunter structure melee polish + floating numbers (P1)

**Owning docs:** `controls.README.md`, `construction.README.md`, `ui_audio.README.md` (FX note), WP-09 checklist

Follow-up to CP-15 / CP-17: make Hunter melee vs buildings footprint-aware (stand at the edge, not the solid center), and ship world-space floating combat numbers (WP-09). Started 2026-11-26.

> **Verification status: code-reviewed only — not run in Godot.** Godot is not installed on the dev machine by choice. A `[x]` means "written and reviewed", *not* "ran green". Editor / match smoke stays open.

### How to pick this package up

Everything needed is in this section plus the files it names. Floating-number checklist detail lives under **WP-09** above.

**Environment:** Godot is **not installed on the dev machine, by choice — do not install it.** Verify by reading code.

**Reuse:** `MoveClickMarker`-style local FX (`FloatingNumber.spawn` / `spawn_on`) · `RepairSkill.approach_point` pattern · `AttackController` · `Building.selection_hit_radius` / `apply_damage`.

### A — Hunter structure melee polish — landed, reviewed

- [x] `StructureMelee` (`src/combat/structure_melee.gd`): footprint-aware `reach` / `in_range` / `approach_point`
- [x] `AttackController.in_attack_range` uses `StructureMelee` for `Building` targets
- [x] `_clickable_enemy_building_at` hit floor 56 px; chase / `_server_attack_building` use approach point
- [x] Stuck-move clears when already in melee range of the acquired building target
- [x] Hunter bot `_nearest_hunter_target` includes buildings
- [x] `Building.flash_attack_target_circle` for red attack feedback on structures

### B — Floating numbers (WP-09) — landed, reviewed

- [x] `FloatingNumber` Kind DAMAGE / CRIT / LIFESTEAL / REGEN → white / yellow / green; rise + fade
- [x] Wired from melee (unit + building), lifesteal, regen (batched ≥ 1), tower projectile hit
- [x] Checklist + notes: see **WP-09** (MoveClickMarker-style API was the chosen default)

### C — Documentation — landed

- [x] `tasks/working_packages.README.md` — WP-09 Done; this WP-18 section; milestones
- [x] `tasks/checkpoints.README.md` — CP-18 changelog + evidence
- [x] `docs/controls.README.md` — footprint approach vs structures; floating combat numbers
- [x] One-liners in `construction.README.md` / `ui_audio.README.md` where helpful

### D — Verify without Godot — editor run open

- [x] Static / code review of A–B
- [ ] (→ WP-37) Confirm in the editor: Hunter RMB / A-move vs Wall / Tower / Mine (approach edge, flash, damage numbers); floating white/yellow/green on melee / crit / lifesteal / regen / tower hit
- [x] Run relevant `scripts/test/*.ps1` runners (`integration_test.cmd`, CP-34)

### Depends on

- CP-15 / CP-16 structure combat + repair approach pattern (done)
- CP-17 Hunter RMB `_request_attack_building` (done; editor pass still open)
- WP-09 floating-number scope (checklist Done above)

---

## Feedback batch 2026-11-28 — WP-19 … WP-24 (+ WP-11 refresh)

Playtest feedback collected on 2026-11-28, split into packages. Each package names the **checkpoint (CP) it lands as** and the **acceptance checks** that must be written into `checkpoints.README.md` when it lands (changelog row + evidence table, same format as CP-16 … CP-24).

**Environment update (2026-11-28): Godot 4.7.2 IS installed** (`Godot_v4.7.2-stable_win64_console.exe`). This batch was verified with a full `--import` plus every headless test scene (all new tests PASS); `[x]` = implemented + headless-tested, not yet checked visually in the editor or a real multiplayer match. The "Godot is not installed" notes in WP-16 / WP-17 are outdated. Hard invariants from WP-16 (§ "How to pick this package up") apply to every package below.

| WP | Topic | Prio | Lands as |
| --- | --- | --- | --- |
| WP-19 | Grid pathfinding around structures | P0 | Reverted |
| WP-20 | HUD quick fixes: Tests vs Settings, audio popup side, `F` center / follow | P1 | CP-26 |
| WP-21 | Build panel rework: `[Hotkey] Name` buttons, inline destroy confirm, direct tower picks, AI button art | P1 | CP-27 |
| WP-22 | Unified `StatUpgradeCard` (level-up + shop) | P1 | CP-28 |
| WP-23 | Defense formula fix + shop price scaling / stat levels | P0 | CP-29 |
| WP-24 | Heal Tower (heals own Walls) | P1 | CP-30 |
| WP-11 | Hunter sword attack animation (existing package, refreshed below) | P1 | CP-31 |

Suggested order: **WP-23** (balance bug, small) → **WP-20** (small, isolated) → **WP-19** → **WP-21** → **WP-22** (needs WP-23 data for shop levels) → **WP-24** (uses the 4th build slot from WP-21) → **WP-11**.

---

## WP-19 — Grid pathfinding around structures (P0) — reverted

NavGrid grid pathfinding was removed after it caused multiplayer movement failures. `NavigationPaths.to_point(from, to)` again returns a single straight-line waypoint. No NavGrid implementation or tests remain. Successor: **WP-26** (lightweight "straight first, detour only when needed").

---

## WP-20 — HUD quick fixes: Tests panel, audio popup, `F` camera (P1)

**Owning docs:** `ui_audio.README.md`, `controls.README.md` §2, `project_architecture.README.md` §8 (sandbox)

### A — Sandbox Tests panel overlaps the Settings gear

Gear dock: top-right, offsets L −88 / T 12 / R −16 / B 92 (`ui/widgets/settings_menu/settings_menu.gd` `_dock_top_right`). Sandbox Tests panel: `PRESET_TOP_RIGHT` L −250 / T 12 / R −16 / B 150 on `CanvasLayer` 100 (`game/sandbox/sandbox_panel.gd` `_build_tests_panel`) — fully covers the gear and swallows its clicks. `SandboxControls` (`game/match/sandbox_controls.gd`) can sit at the same place when the Tests panel is absent.

- [x] Move Tests / Stats / `SandboxControls` right edge to `-(88 + 12)` (left of the gear) **or** push their top below the gear (`top ≥ 104`); pick one and use a shared constant (e.g. `SettingsMenu.DOCK_RESERVED_RECT`) so the panels never re-overlap
- [x] Collapsed state (`COLLAPSED_HEIGHT` 48, `G`) must also stay clear of the gear
- [x] Update `ui_audio.README.md` sandbox chrome layout + root `README.md` runtime table

### B — Audio settings open to the left of the gear

`SettingsMenu._place_overlay` currently puts the overlay **under** the gear, right-aligned to the screen.

- [x] Overlay anchored to the gear's left edge: `x = btn_rect.position.x - overlay_size.x - 8`, `y = btn_rect.position.y` (top-aligned with the gear); clamp into the screen
- [x] Outside-click close (`_input`) unchanged
- [x] Doc line in `ui_audio.README.md`

### C — `F`: center on own character, hold = follow

Today only `C` snaps (`game/camera/match_camera.gd` `_unhandled_input` → `_snap_to_local_unit`), and `C` is context-sensitive (Crystal Mine hotkey in build mode). `F` is unused anywhere.

- [x] `F` press → `_snap_to_local_unit()` (same as `C`)
- [x] `F` held → follow: every `_process` while `Input.is_physical_key_pressed(KEY_F)` re-centers on `_local_unit()` (smooth or hard lock); edge scroll / MMB drag paused while following; release → free camera stays where it is
- [x] Dead / observer: `F` does nothing (same as `C`)
- [x] Not while typing in a `LineEdit` (future chat, WP-10)
- [x] Docs: `controls.README.md` §1.4 / §2, root `README.md` camera line

### Checkpoint on landing → CP-26

Tests / Stats / SandboxControls clear of gear · audio overlay left of gear · `F` tap center + hold follow · docs updated · `tools/test/test_wp20_hud.py` (offsets, key wiring).

### Open decisions

- [x] Keep `C` as camera key next to `F`, or make `C` Mine-only? **Decided 2026-11-28: `C` is Mine-only, `F` is the only center / follow key.**

---

## WP-21 — Build panel rework: `[Hotkey] Name` layout, inline destroy confirm, direct tower picks (P1)

**Owning docs:** `construction.README.md` §2–§3, `controls.README.md` §1.6, `ui_audio.README.md`

Current state (working tree, `ui/hud/building_panel/building_panel.{gd,tscn}`): build options are icon buttons captioned `"Wall [W]"` with a separate cost row; Upgrade `"Upgrade [W]\n+X HP"`; tower picks `"+10% Dmg [1]"`; Destroy `"Destroy [D]"` opens a floating `ConfirmationDialog` (`_ensure_destroy_dialog`). Tower pick **buttons** are already clickable once a tower is selected, but the **number keys 1–4 only work after pressing `T`/`U`** (`_tower_upgrade_hotkey_pending`), with no visual cue.

### A — Uniform action buttons

- [x] One reusable button scene `ui/hud/widgets/hotkey_action_button.tscn` (`HotkeyActionButton`): left badge `[W]` (hotkey), then name, optional icon + cost row underneath; states normal / hover / disabled / armed
- [x] Used for **Wall, Tower, Mine, Upgrade, Destroy, Yes, No** (and the 4 tower picks) — caption format `[Hotkey] Name`, e.g. `[W] Wall`, `[T] Tower`, `[C] Mine`, `[U] Upgrade`, `[D] Destroy`, `[Y] Yes`, `[N] No`
- [x] Build grid 2×2: Wall · Tower / Mine · (free slot for Heal Tower, WP-24)
- [x] Fixes the WP-16 open decision "build-button row overflows horizontally"
- [x] `BuildingPanel.is_armed()` + `"building_ui"` group contract unchanged

### B — AI-generated button art

- [x] Write image prompts (one per button kind + shared frame) into `assets/sprites/buttons/ai/PROMPTS.md`: consistent style, size (e.g. 256×96 frame, 128×128 icons), transparent background, crystal / lava palette matching `crystal_assets_128`
- [ ] Generate externally, drop PNGs into `assets/sprites/buttons/ai/`; until then `HotkeyActionButton` falls back to existing `BuildingIcons` / `StatIcons` + `ui/styles/button_*_style.tres`
- [x] Wire textures via exported `Texture2D` on the widget (no code change needed when art arrives)

### C — Inline destroy confirmation

- [x] `[D] Destroy` (button or key) swaps the footer to an inline row: **"Are you sure?"** + `[Y] Yes` / `[N] No`
- [x] `Y` / Enter confirms → `ConstructionManager.request_destroy` for all `_managed_buildings`; `N` / Esc / selection change / mode change cancels
- [x] Remove `ConfirmationDialog` (`_ensure_destroy_dialog`, `_destroy_dialog_open` guard) — other hotkeys stay blocked while the inline confirm is shown
- [x] Runner `A`+LMB destroy path (`HudMode.can_runner_a_destroy`) — decide: keep instant, or route through the same confirm (see Open decisions)

### D — Tower upgrades usable as soon as a tower is selected

*Superseded: the Tower picks were removed in WP-33 (CP-51); Towers now take a one-time specialization `[1]–[4]` from research (WP-27).*

- [x] Number keys `1`–`4` act directly in `BUILDING_MANAGE` with a tower selected (drop the `_tower_upgrade_hotkey_pending` gate); `T`/`U` become no-ops or just focus the pick grid
- [x] Pick buttons show their hotkey via `HotkeyActionButton` (`[1] Damage`, `[2] Speed`, `[3] Crit`, `[4] Range`) and the cost row
- [x] Works for group-selected towers (mass pick, existing `_on_pick_pressed` loop)

### Checkpoint on landing → CP-27

`HotkeyActionButton` used for all panel actions · inline Yes/No destroy confirm (dialog removed) · 1–4 picks without `T` · prompts file + art slots · docs (`construction.README.md`, `controls.README.md` hotkey table) · `tools/test/test_wp21_build_panel.py`.

### Open decisions

- [x] `A`+LMB destroy: **stays instant** (CP-27)

---

## WP-22 — Unified stat upgrade card: level-up rework + shop (P1)

**Owning docs:** `stats.README.md` §1.3.1 (level-up rewards), `economy.README.md` §4 (shop), `ui_audio.README.md`

Today two separate ad-hoc card builds:
- Level-up: `ui/hud/hunter_upgrade_panel.{gd,tscn}` — three `Button`s 128×150, font 12, one text blob `"<Rarity>\n\n+X Stat\n\nRange: a–b"`, rarity-tinted `StyleBoxFlat` (`_apply_rarity_style`)
- Shop: `ui/hud/item_shop_panel/item_shop_panel.gd` `_make_buy_card` — `Button` 150×118, `"+X Stat\nN Crystals"`

### Open

- [x] `ui/hud/widgets/stat_upgrade_card.{tscn,gd}` (`StatUpgradeCard`): inputs `stat`, `value`, `is_percent`, optional `range: Vector2`, optional `accent_color`, optional `cost` + `affordable`, optional `level`; emits `pressed`
- [x] Layout (top → bottom): stat icon (large, `StatIcons.icon`) · stat name (`StatIcons.display_name`) · **big** bonus line `+X` (e.g. `+12 Defense`, `+8 %`) · range in brackets below `(X – Y)` · footer slot (cost or level)
- [x] Single formatting helper for both callers (merge the two `format_bonus` variants in `HunterUpgradeProgression` / `ShopCatalog` into e.g. `StatIcons.format_bonus(stat, value, is_percent)`)
- [x] Level-up panel: cards **noticeably larger** (target ~200×260, font ≥ 16), **no rarity text** — rarity shown only by border / background color (`RARITY_COLORS`), optional subtle glow for Legendary
- [x] Level-up: range shown as `(min – max)` under the bonus (`HunterUpgradeProgression.format_range`)
- [x] Shop buy cards use the same widget: footer = cost (green / red by affordability) + **current level** of that stat item (`Lv 3`, from WP-23)
- [x] Panel sizes in `hunter_upgrade_panel.tscn` / `item_shop_panel.tscn` grown to fit; no overlap with BuildingPanel / minimap
- [x] Add the card to `ui/widgets/ui_kit/ui_kit.tscn`
- [x] `tools/test/test_wp22_cards.py` (widget exists, both panels instance it, no rarity name in card text)

### Checkpoint on landing → CP-28

`StatUpgradeCard` shared by level-up + shop · larger color-only rarity cards · `+X Stat` emphasized · `(X – Y)` range line · shop shows level + cost · docs.

### Depends on

- WP-23 (shop level / scaled price data) for the shop footer

---

## WP-23 — Defense formula fix + shop price scaling (P0)

**Owning docs:** `stats.README.md` (defense), `economy.README.md` §4 (shop)

### A — Defense is broken

`CombatDamage._resolve` (`src/combat/damage.gd:28-29`): `damage = max(0, raw - defense * 0.25)` — flat subtraction. At 100 defense every hit loses 25; Tower shots deal 12 (`tower_def.tres`), so the Hunter is **immune from ~48 defense on**. Defense sources stack uncapped: shop `+4` per buy (`ShopCatalog`), level-up `2–5 × rarity` (up to 17.5).

- [x] Replace with diminishing returns: `damage = raw * K / (K + defense)` with `K` configurable (default `100` → 100 def = −50 %, 300 def = −75 %, never 0)
- [x] Put `K` (`defense_constant`) in a resource (e.g. `balance/rules/combat.tres` or `StatBlock`-adjacent config), not hard-coded
- [x] Negative defense (if ever possible) → clamp to 0 or amplify — document the choice
- [x] Route Hunter melee vs structures through `CombatDamage` (closes WP-16 open decision "bypasses CombatDamage") — structures keep defense 0 for now
- [x] Selection panel tooltip / stat display: show effective reduction `%` next to defense
- [x] Update `tests/combat/melee_damage_test.gd` / `tower_projectile_test.gd` expectations; `docs/stats.README.md` defense formula row

### B — Shop stats get more expensive + show level

`ShopCatalog.ITEMS` has fixed costs 35–50; `Unit._server_shop_buy` always charges `entry.cost`; level = only derivable by counting ids in `Unit.shop_inventory`.

- [x] `ShopCatalog.level_of(inventory, id)` = count of that id; `ShopCatalog.cost_for(entry, level)` = `round(cost * cost_growth^level)` with `cost_growth` configurable per item (default `1.35`)
- [x] `_server_shop_buy` validates + charges the scaled cost (host-authoritative); client UI only displays it
- [x] Sell refunds the price paid for the **last** level (so buy → sell is still neutral)
- [x] Expose current level + next cost to the panel (feeds WP-22 footer)
- [x] Tests: cost curve + buy/sell neutrality (`tools/test/test_wp23_balance.py`, headless shop test if feasible)
- [x] `docs/economy.README.md` §4 cost table

### Checkpoint on landing → CP-29

Diminishing-returns defense with configurable `K` · structure melee through `CombatDamage` · scaled shop prices + per-item level + matching refund · tests + docs.

### Open decisions

- [x] Formula / `K` value: `raw * 100 / (100 + def)`, `K` in `balance/rules/combat.tres` (CP-29)
- [x] ~~`cost_growth` per item~~ superseded: fixed prices 100 / 500 / 2500 per level (WP-33 H-23, CP-51)

---

## WP-24 — Heal Tower (heals own Walls) (P1)

**Owning docs:** `construction.README.md`, `building.README.md`, `economy.README.md` (cost)

### Open

- [x] Append `BuildingDef.Kind.HEAL_TOWER` (append only — stored kind ints in `.tres` / `vision_knowledge.gd` must stay valid)
- [x] New `BuildingDef` fields: `heal_radius`, `heal_per_second`, `heal_growth` (per level); new def `balance/buildings/heal_tower.tres` (2×2, placeholder cost / HP, ×1.8 cost growth like the others)
- [x] Scene `src/buildings/heal_tower.tscn` (instance of `building.tscn`, like `tower.tscn`)
- [x] `Building._tick_active` new arm `_tick_heal`: host-only, every tick heal own **finished Walls** within `heal_radius` via existing `Building.repair(amount)` (HP only, not shield; skips `UNDER_CONSTRUCTION`; respects `is_damaged()`)
- [x] Optional cosmetic: green beam / pulse + `FloatingNumber.Kind.REGEN` on healed walls (local-only, batched ≥ 1)
- [x] `ConstructionManager`: `HEAL_TOWER_SCENE` / `_DEF` preloads, `scene_for` / `def_for` branches
- [x] `BuildingIcons`: texture key + `key_for_kind` branch (placeholder: tinted tower until AI art from WP-21 B)
- [x] `BuildingPanel`: 4th build slot (`[H] Heal Tower`), all kind matches (`_build_key_for_kind`, stat rows, upgrade caption); upgrades are plain level-ups (no picks)
- [x] `SelectionPanel._show_building` / `_bind_building_stat_values`: heal/s + radius rows
- [x] `last_known_building_layer.gd`: kind color
- [x] Range indicator ring while selected / placing (CP-40)
- [x] Headless `tests/construction/heal_tower_test.gd`: heals damaged own wall in range, ignores foreign / out-of-range / shield / under-construction
- [x] Docs: `construction.README.md` new structure section, `economy.README.md` cost row

### Checkpoint on landing → CP-30

Heal Tower kind + def + scene · host `_tick_heal` via `Building.repair` · build slot `[H]` · selection rows · tests + docs.

### Open decisions

- [x] Targets: **every own structure** (CP-42)
- [x] Stacking: stacks (CP-30 / CP-42)
- [x] Hotkey `H` (CP-30)

---

### Follow-up 2026-11-28 (user feedback after first landing)

- [x] `C` no longer centers the camera — `F` is the only center / follow key (CP-26)
- [x] Upgrade hotkey = build key: `[W] Upgrade` for Walls, `[C] Upgrade` for Crystal Mines; `U` removed (CP-27)
- [x] Heal Tower upgrades only heal **amount** or **frequency** (`[1] Amount` / `[2] Frequency`, `BuildingDef.HealPath`, +20 % per pick; level-up itself only raises HP / cost / build time) (CP-30)
- [x] All god-mode / sandbox UI in the **left** screen half (`game/sandbox/sandbox_layout.gd`, top-left anchored; briefly right, moved left on request) (CP-26)
- [x] Layout relies on `canvas_items` / `keep` stretch (logical 1920×1080) — checked in `project.godot`

---

## WP-11 refresh (2026-11-28) — Hunter sword attack animation

Concrete findings for the existing **WP-11** checklist above:

- `assets/sprites/items/melee/Weapon_sword.png` (200×100) exists and is unused — use it as the sword sprite
- `unit.tscn` / `hunter.tscn` have no `AnimationPlayer` / weapon node; melee resolves host-only in `Unit._perform_melee` → `_perform_melee_on_unit` / `_perform_melee_on_building`; clients only see floating numbers via `_rpc_floating_number`
- [x] Add `Weapon` (`Sprite2D` pivot at the grip) + `AnimationPlayer` with a `swing` arc (~0.2 s) to `hunter.tscn`
- [x] Unreliable `_rpc_swing(target_pos)` broadcast from `_perform_melee` (or piggy-back on the floating-number RPC) → every peer plays `swing` aimed at the target; cosmetic only, no change to damage timing
- [x] Swing duration scales with `attack_interval` (never longer than the cooldown)
- [ ] Optional: small impact flash on the target
- [x] **Checkpoint on landing → CP-31:** weapon node + swing anim + RPC · `tools/test/test_wp11_swing.py` · docs (`gameplay.README.md` presentation note)

---

## WP-26 — Lightweight detour pathfinding around structures (P1) — landed 2026-12-25

**As built** (`controls.README.md` §4.1; the plan below is kept for its reasons): `NavigationMap` instead of `Detour`. Straight first, then `AStarGrid2D` with 16 px points per body size, terrain included. Differences from the plan: an unreachable target leads to the nearest reachable point instead of a straight line into the wall; the grid is kept and compared with the structures at each search; no kill switch; a stuck unit searches again by itself. Not done: reproducing the WP-19 freeze (step A) and the browser run; the native host with three clients moves, fights and finishes a match. Longest search on the full map about 6 ms, closed-off targets about 2 ms, terrain about 40 ms per body size at the start.

**Owning docs:** `controls.README.md` §1.2 (movement), `building.README.md` (grid / footprints), `project_architecture.README.md` (`src/navigation/`)
**Replaces:** WP-19 (reverted, see CP-25). **Lands as:** CP-44.

### Problem

Every move is a straight line: `NavigationPaths.to_point(from, to)` returns `[to]`. Structures block bodies but not paths, so units slide along walls and can get stuck behind them. Where this shows up:

- Plain right-click moves and Hunter bot chases into a base
- Walk-to-build (CP-32) and Hunter melee on a structure inside a row
- Runner repair in dense wall rows and blocks: CP-43 tried a repair-only fix and was reverted. The open issue is still there.

### Why WP-19 broke, and what this package does differently

WP-19 (`NavGrid`, 333 lines, removed in `5e95403`) replaced **every** move with a full A* path. It also kept a persistent grid with lazy dirty rebuilds from `Building._ready` / `_exit_tree`, cached partial paths, snapped start cells, and re-pathed every moving unit on each build or destroy. Units stopped moving in multiplayer. The cause was never recorded, and there was no fallback to the straight line.

This package uses **"straight first, detour only when needed"**:

1. **Straight line by default.** If the segment `from → to` does not cross a structure, the result is exactly today's `[to]`. Movement in the open field does not change.
2. **A\* only when the line is blocked.** Build a throwaway `AStarGrid2D` on the existing build grid: 48 px cells, origin `Unit.MAP_BOUNDS.position`, 106×74 cells. Only structure footprints count as obstacles.
3. **Always fall back to the straight line.** If there is no path, only a partial path, an error, or the package is switched off, the result is `[to]`. The result is never empty, which is the failure mode WP-19 had.

### Hard invariants (each one gets a test)

- [ ] `to_point(from, to)` with `from != to` never returns an empty array
- [ ] The last waypoint is always exactly `to`, so the arrival checks keep working unchanged (`BuildOrder.in_reach`, `RepairSkill.in_range`, attack range)
- [ ] Unblocked segment → result is identical to `[to]`
- [ ] The unit's own start cell never counts as solid, even if the unit overlaps a footprint
- [ ] Host only. No new RPC, no new synced state, no client-side change.
- [ ] No persistent grid, no path cache, no global re-path. No changes to `Building._ready` / `_exit_tree` or the `ConstructionManager` lifecycle.
- [ ] Kill switch: `detours_enabled = false` makes the code take exactly today's path

### A — Reproduce the WP-19 freeze first (no project changes)

- [ ] Add a `git worktree` at `5e95403^` and build it there. Run the multiplayer check against it: `scripts/test/smoke_test.ps1` and/or `python3 tools/validate.py` with two Chromium sessions. Scenario: a Runner builds walls and then has to keep moving.
- [ ] Record the reproduced root cause here (or "not reproducible" with the exact steps tried)
- [ ] If the cause touches something this design keeps (for example `AStarGrid2D` itself, or the waypoints `PathFollow` receives), adjust the design before step B

### B — Implementation (target ≤ ~150 lines of new code)

- [ ] `src/navigation/detour.gd` (`Detour`, static helpers):
  - `obstacle_rects()`: footprint rects of group `"buildings"` plus the `"item_shop"` footprint, collected fresh on each call
  - `segment_blocked(from, to, rects, clearance)`: segment against rects grown by `clearance`
  - `find_path(from, to, clearance)`:
    - Builds the grid, marks the footprint cells solid and forces the start cell free
    - If the target cell is solid, uses the nearest free cell within 2 rings, else returns no path
    - Uses `DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES` and `get_point_path` **without** partial paths
    - String-pulls the result with `segment_blocked` (no corner cutting), then appends the exact `to`
    - Returns an empty array on any failure
- [ ] `NavigationPaths.to_point(from, to, clearance := 0.0)`:
  - Returns `[to]` when the switch is off, when there is no `ConstructionManager` (group `"construction_manager"`), when there are no obstacles, when the segment is not blocked, or when `find_path` returns nothing
  - Otherwise returns the detour
- [ ] `UnitMovement.clearance`, set once by `Unit` from `_body_radius()` (default 16), so none of the ~20 `order_move` call sites change
- [ ] Kill switch: `detours_enabled` in a new `balance/rules/navigation.tres`, following the pattern of `combat.tres`, `economy.tres` and `match.tres`. Covered by `balance_data_test`.
- [ ] Structures appearing in an active path: **no** global re-path. The existing re-aim timers handle it: repair 0.5 s, build `BuildOrder.REPATH_SECONDS` 0.5 s, Hunter bot 0.35 s. Plain moves slide along the new wall, as they do today.
- [ ] Cost check: count A* runs per unit per second in a match with heavy building. If any call site asks for a detour every physics frame (for example `_chase_combat_target` re-ordering while `has_order()` is false), throttle **at that call site**, not with a cache in `NavigationPaths`.

### C — Tests

- [ ] Headless `tests/navigation/detour_test.gd` (+ `scripts/test/detour_test.ps1`):
  - Open field returns exactly `[to]`
  - A single wall between start and target gives a detour where every leg is unblocked and the last waypoint is `to`
  - An L-shape works
  - A closed box falls back to `[to]`
  - A start inside a footprint returns a non-empty path
  - A target inside a footprint still ends at `to`
  - Switch off returns `[to]`
  - No `ConstructionManager` returns `[to]`
- [ ] The CP-43 scenario: a Runner repairs every damaged Wall in a 1×6 row and in a 2×3 block. Record which ones are still unreachable (fully enclosed Walls are expected to fail).
- [ ] Extend `tests/navigation/move_command_test.gd`: a real walk around a wall arrives within `PathFollow.ARRIVE_DISTANCE`
- [ ] Performance: worst-case detour on the full map with about 200 structures. Log the average and maximum ms in CP-44 (budget: 2 ms average).
- [ ] **Multiplayer regression (the old bug):**
  - Use `python3 tools/validate.py`, with two Chromium sessions on a real export
  - After building, Runners still move in both sessions
  - A Runner walks around a wall to a click target
  - The Hunter bot reaches a Runner behind a wall

### D — Docs and rollout

- [ ] `controls.README.md` §1.2: movement rules plus the kill switch. `project_architecture.README.md`: navigation section.
- [ ] Move CP-04 "Straight-line movement" to "straight + detours". Re-evaluate the CP-43 limitation.

### Checkpoint on landing → CP-44

Straight-first detours via `Detour` / `NavigationPaths` · invariants tested · kill switch in `navigation.tres` · WP-19 root cause recorded · browser multiplayer regression green · performance numbers logged · docs.

### Addition 2026-12-02 — terrain (for WP-38 Volcano map)

Cliffs and lava on the Volcano map are concave obstacles. Without a detour, clicks from the lowland onto a plateau get stuck at the cliff edge, and the Hunter bot never finds the ramp.

- [ ] **Static terrain mask:** `Detour` holds a "distance to the nearest terrain obstacle" value per 48 px cell.
  - It is computed **once** per map from the map's `terrain_obstacle_polygons()`. The map never changes, so this does not break the "no persistent grid" rule, which only covers structures.
  - A cell is blocked for a query when `dist < clearance`. Structure footprints are still collected fresh on each call.
- [ ] `segment_blocked` also tests terrain (via the mask or `Geometry2D` against the grown polygons)
- [ ] `clearance` = role body radius (Runner 14 / Hunter 28, WP-38 C). The door cell (24 px to the Wall edge) is free for Runners and blocked for the Hunter.
- [ ] Tests in `detour_test`:
  - lowland → plateau runs over the ramp
  - Hunter clearance vs door cell
  - closed gate → fallback `[to]`
  - Hunter bot reaches a Runner on a plateau without a gate

### Open decisions

- [ ] Re-path plain move orders when a structure appears in the way? Default: no. The existing re-aim timers only cover repair, build and the bot.
- [ ] Clearance: body radius only (default) or an extra one-cell ring around structures
- [ ] Do structures under construction block paths? Default: yes, because they already collide.
- [ ] Enclosed Walls that have no free side: unrepairable (default), or allow repair across a neighbouring Wall

---

## Design direction 2026-11-30 — Research, the farm loop, the second currency, several Hunters (WP-27 … WP-31)

Agreed in a design discussion on 2026-11-30. The packages below implement it. **Owning docs to update when they land:** `gameplay.README.md`, `economy.README.md`, `construction.README.md`, `building.README.md`, `stats.README.md`.

### The core loop this design builds on

- Early on, Runners barricade themselves behind **Walls**. Upgraded Walls get tougher, so one Hunter hit cannot destroy them.
- The Hunter **farms** Walls: his Crystal income comes from damage (`hunter_crystals_per_damage`). The longer nothing stops him, the stronger he gets.
- The Runner **heals the Wall back** (repair, Heal Tower). The open question is how greedy he can be.
- **Towers drive the Hunter away** and can **kill** him. A dead Hunter ends the match with a Runner win; this already exists (`GameManager`: `living_hunter_ids().is_empty()` → `_finish_match("runner")`). This must be balanced so the first Towers punish farming but do not kill an early Hunter who retreats in time (WP-28).
- Roles: **Wall + Heal Tower hold**, **Tower drives away / kills**. In practice the Heal Tower heals Walls, because the Hunter does not reach anything behind them.

### Why today's Tower picks are not a real choice

Against a **single** target, damage, attack speed and crit all just raise damage per second:
- Defense is a percentage since WP-23 (`raw × K / (K + def)`), so hit size does not matter.
- Crit is variance around the same mean.
- Splash would have nothing to hit.

Only range is different. Heal amount vs frequency has the same problem (both are heal per second). Research must therefore unlock things that **change the Hunter's decisions**, not more DPS.

### Decisions

| Topic | Decision |
| --- | --- |
| Research Center | One **per player**, own research. Research stays when the center is destroyed; new research needs it rebuilt. |
| Towers | Always buildable. Each level only adds **damage**. **Specializations** are researched: Focus, Frost, Wound, Warden. |
| Wall shield | Only through research (today automatic from Wall Lv 15). |
| Heal Tower | **One** target. Emergency heal and shield regeneration are researched. |
| Farm loop | Limited in the balance data: income per structure drops off, so healing a Wall cannot feed the Hunter forever. |
| Tower can kill the Hunter | Yes → match ends. Early numbers must be balanced (WP-28). |
| Second currency | **Resonance crystals**, mined from deposits on the map. Their purpose is to make Runners leave the base. They pay for research and, **from a set level on, for upgrades of every building except the Crystal Mine** (the lower levels stay Crystal-only; the Crystal Mine never needs them). Hunter use of resonance crystals is out of scope for now. Research can also make mining faster. |
| Helper NPCs | Collectors that carry resonance crystals; the Hunter can kill them. Own mining must stay the better option. |
| Several Hunters | Caught Runners become weaker Hunters ("Catchers", infection), plus the starting Hunter count scales with player count. Own package. |

### Order

Each step stays playable and testable on its own. **Updated 2026-11-30:** the Hunter rework comes first, because the Runner curves (Mine, Wall, Tower) are balanced against how fast the Hunter grows.

0. **WP-32** Hunter rework: skills per level (Q/W/E/R) + item shop, then derive the Hunter's power curve
0b. **WP-33** Runner curves + structures (Mine "M", Wall / Tower / Heal Tower per-level growth, picks removed)
1. **WP-27** Research Center, paid with normal Crystals

**Requirements specification:** `docs/progression_rework.README.md` (WP-32, WP-33, WP-27: requirements with IDs, numbers, UI, acceptance checks, step-by-step implementation plan).
2. **WP-28** Farm loop + early balance (Tower vs Hunter)
3. **WP-29** Resonance crystals + deposits
4. **WP-30** Collector NPCs
5. **WP-31** Several Hunters / infection

---

## WP-27 — Research Center + research tree (P1) — landed (merge e2c662c), checkpoint CP-45

**Owning docs:** `construction.README.md`, `building.README.md`, `economy.README.md`, `controls.README.md` (hotkeys). **Lands as:** CP-45.

**Status 2026-12-02:** implemented by three parallel agents and merged (`3622af1` system + panel + spec buttons, `b782337` tower effects + Hunter Frost / Wound status, `e2c662c` base + character effects + Dodge Roll). Full `integration_test.cmd` (smoke + web): 49 passed, 0 failed, 4 skipped. Authoritative description: `docs/research.README.md`. Decisions taken by the agents: `R` builds / upgrades the center, `E` opens the Research panel, keys `1`–`4` specialize a Tower without a spec; research keeps running while the center upgrades; sandbox "Instant build" also makes research instant; Wound cuts lifesteal **chance** (not amount); Frost / Wound refresh to full duration, the stronger effect wins; Dodge Roll along the movement (toward the cursor when standing), Walls stop it, no invulnerability; Emergency Heal hits the most-hurt structure. Open: Research Center art is a placeholder; Frost / Wound have a tint but no status icons; clicking the Dodge slot while standing still does nothing; nothing playtested.

**Requirements: `docs/progression_rework.README.md` §5–§7 (authoritative since 2026-11-30).** Changes against the checklist below:
- 12 research in three tabs: **Tower** (Focus, Frost, Wound, Warden), **Base** (Wall Shield, Emergency Heal, Shield Restore, Repair Efficiency) and **Character** (Toughness, First Aid, Light Feet, Dodge Roll). Dorns / thorns is not part of it.
- The research panel uses the existing `StatUpgradeCard` design, like the Item Shop.
- Tower specialization: once per Tower, free after the research, never switched.
- Research Center key `R`.

*Historical, superseded by the status above.* **State 2026-11-30 (paused for WP-32, not runnable, not tested):** data side started and uncommitted:
- `src/research/research_def.gd`, `src/research/research_catalog.gd`, `balance/research/*.tres` (7 research)
- `balance/buildings/research_center.tres`
- `BuildingDef`: `RESEARCH_CENTER`, `TowerSpec`, picks removed, `tower_damage_growth` / `heal_amount_growth` / `mine_output_per_level`
- Per-player research in `GameManager`
- First curve draft in `balance/buildings/*.tres`; the Hunter's `max_health` is 160

`building.gd`, `ConstructionManager`, the UI and the tests do **not** match this yet, so the project does not run in this state. The curves get redone after WP-32 (Mine curve "M": output ×1.6 / cost ×1.8 per level, payback 60 s → ~170 s, preferred over the stricter first draft).

### A — Building

- [x] Append `BuildingDef.Kind.RESEARCH_CENTER` (append only, like `HEAL_TOWER`), with `balance/buildings/research_center.tres` and `src/buildings/research_center.tscn`. Follow the Heal Tower pattern (WP-24): `ConstructionManager` preloads, `BuildingIcons`, `last_known_building_layer` color, minimap.
- [x] **One per player** (placement validator rejects a second one)
- [x] Build slot in `BuildingPanel` (hotkey to be decided; must not clash with W / T / C / H / D)

### B — Research state

- [x] Per-player research state on the host: `research_levels: Dictionary` (research id → level), replicated to the owning player for the UI only
- [x] Research definitions as `.tres` under `balance/research/` (cost per level, research time, max level, effect values), one file per research
- [x] Research runs in the Research Center with a visible timer (greyed countdown, see `docs/guidelines/guidelines.md`), and only one research runs at a time per center
- [x] **Destroyed center:** finished research stays, a running research is cancelled (refund to be decided), no new research until rebuilt
- [x] Host validates every research start and every specialization pick (the client only displays)
- [x] Paid with normal Crystals until WP-29 adds the second currency

### C — Research content (first version)

| Research | Effect |
| --- | --- |
| Tower: **Focus** | Damage rises the longer the Hunter stays in range (resets when he leaves) |
| Tower: **Frost** | Hits slow the Hunter's attack and movement |
| Tower: **Wound** | Hits reduce the Hunter's lifesteal and regeneration |
| Tower: **Warden** | Large range bonus |
| Wall: **Shield** | Unlocks the Wall shield, further levels raise its strength / recharge (replaces `shield_unlock_level` 15) |
| Heal Tower: **Emergency heal** | Large heal burst when the target falls below a threshold (e.g. 30 %), with cooldown |
| Heal Tower: **Shield regeneration** | Heal Tower also restores Wall shields |

- [x] **Towers:** level-up raises damage only (replaces the per-level `TowerPath` picks). A researched specialization is chosen **once per Tower**. `TowerPath` ints are sent in RPCs and index `Building.tower_picks`: keep the enum append-only and migrate the stored picks. Remove the old picks only once nothing reads them.
- [x] **Heal Tower:** one target per pulse. Remove `heal_extra_target_levels` (10 / 18). `HealPath` AMOUNT / FREQUENCY picks are replaced by the researched abilities.
- [x] Specializations stay open for several targets / splash later (WP-31), but are built for one Hunter first

### D — UI

- [x] Locked options are shown greyed out with a lock icon and a short hint ("Needs research: Frost"), readable in under 3 s
- [x] Research Center panel: research list as icons + level + cost + timer. Details go in a tooltip, not the panel.

### E — Tests

- [x] Headless tests:
  - One center per player
  - Research gating: a specialization cannot be picked without research, also checked on the host
  - Research survives the center's destruction, a running research is cancelled
  - Each specialization's effect: Focus ramp, Frost slow, Wound lifesteal/regen reduction, Warden range
  - Wall shield only after research
  - Heal Tower single target + emergency heal
- [x] `balance_data_test` covers `balance/research/*.tres`
- [ ] Browser validation (`python3 tools/validate.py`): research started by one player does not unlock anything for the other → WP-37

### Open decisions

- [x] Tower specialization: any time after the research, once per Tower, free, never switched (CP-45)
- [x] Refund on cancel / destruction: 50 % (CP-45)
- [x] Hotkey: `R` builds / upgrades, `E` opens the panel (CP-45)
- [x] Wound cuts the lifesteal **chance** in general (incl. Frenzy) (CP-45)

---

## WP-28 — Farm loop limits + early balance Tower vs Hunter (P0) — open

**Owning docs:** `economy.README.md`, `stats.README.md`, `gameplay.README.md`. **Lands as:** CP-46. **Depends on:** WP-27 (Tower damage per level).

### A — Bounded farming

*Status 2026-12-02: largely defused by the structure bounty (CP-51) and 0.05 Crystals / damage (CP-50); WP-36 decides whether a cap is still needed.*

Risk: if repair + Heal Tower heal at least as much as the Hunter deals and no Tower hits him, the Hunter farms forever. The Runners lose nothing, the Hunter keeps growing.

- [ ] Income per structure drops off: each structure counts the Crystals it has paid out. Past a budget (e.g. `N × max HP` worth of damage) the income drops to a reduced rate. The budget slowly recovers.
- [ ] All numbers live in `balance/rules/economy.tres`, next to `hunter_crystals_per_damage`
- [ ] The greed decision stays: letting the Hunter farm for a while is still a choice, it just has a ceiling

### B — Tower can kill the Hunter, balanced for the early game

- [ ] Reference scenarios as a deterministic balance test (time-to-kill tables, no browser) — **partial:** `tests/balance/balance_curve_test` covers "fresh Hunter dies under one Lv 1 Tower after 13.0 s, before he breaks Wall + Tower (19.2 s)" (CP-51); retreat time, shop build vs two Towers and Wall hits per level are still missing:
  - Early Hunter (Lv 1–3, no shop items) at a Lv 1 Wall under one Lv 1 Tower: he loses HP clearly faster than he gains Crystals, but survives if he retreats within a set time (target value to be set in playtest)
  - Same Hunter staying: he dies (the Tower can end the match)
  - Hunter with a typical early shop build vs two Towers
  - Wall HP vs Hunter damage per level: a Wall at level X survives at least Y hits
- [ ] The test prints the numbers into `build/reports/` so balance changes are visible (today only to stdout, `[balance] …`)
- [ ] Docs: the intended curve (who is ahead at which time) in `economy.README.md`

### Open decisions

- [ ] Farm budget size and reduced rate (default proposal: `2 × max HP`, then 25 %)
- [ ] Retreat time an early Hunter must have (default proposal: 5 s under one Lv 1 Tower)

---

## WP-29 — Resonance crystals + deposits on the map (P1) — partly done

**Done (as "Minerals"):** second currency, deposits, digging, minimap, HUD counter, and Minerals + required buildings for high structure levels (`economy.README.md` §2.3, `construction.README.md` §7.1). **Not done:** research still costs Crystals. The checklist below is the original plan.

**Owning docs:** `economy.README.md`, `vision.README.md`, `minimap.README.md`, `gameplay.README.md`. **Lands as:** CP-47. **Depends on:** WP-27.

Purpose: Runners must leave the base. Bunkering stops paying off in the long run.

### A — Currency and deposits

- [ ] Second currency **resonance crystals**; research costs move to it. Normal Crystals stay for building and for the lower levels.
- [ ] HUD: second counter with its own icon, synced like Crystals
- [ ] **Deposits** on the map, away from the bases (for example around the central Item Shop):
  - Mining = standing still for a few seconds (cancelled by movement or damage), so the Runner is vulnerable
  - Finite amount; an empty deposit respawns elsewhere after a delay
  - Spawn positions fair for all players (same distances, mirrored or random from a fair set)
  - First deposits near the bases with a small amount, so the 60 s preparation phase does not depend on them
- [ ] Fog of war: a deposit must be discovered; the minimap keeps known deposits (last-known, like structures)
- [ ] **No base building produces resonance crystals**
- [ ] Optional: **carrying**. The Runner carries the crystals until he delivers them at his Research Center. If he dies, the load drops and the Hunter can destroy it.
- [ ] Optional: the Hunter gets a bonus for kills near a deposit, so he has a reason to guard them

### B — Higher levels need resonance crystals

Bunkering gives a solid base, but no strong late game.

- [ ] New per-level table `resonance_cost_per_level` in `BuildingDef` (0 = Crystal-only level), next to `cost_per_level`; one entry per level (`balance_data_test`)
- [ ] **Every building except the Crystal Mine** (Wall, Tower, Heal Tower, Research Center): levels from a configurable threshold need resonance crystals **in addition** to Crystals. The **Crystal Mine never** needs them (decided 2026-11-30), so the main economy stays independent of the map.
- [ ] **Safety rule:** the levels below the threshold always stay Crystal-only. A Hunter guarding the deposits must never lock a Runner out of basic defense.
- [ ] Host validates and charges both currencies in one step (no partial payment); the client only displays
- [ ] `HotkeyActionButton`: a second cost row with the resonance icon, red when unaffordable; the upgrade tooltip names the missing currency
- [ ] Docs: cost table with both currencies in `economy.README.md`

### C — Mining research (paid with resonance crystals)

| Research | Effect |
| --- | --- |
| **Faster mining** | Shorter mining time per deposit tick |
| **Richer yield** | More resonance crystals per mining tick |
| **Bigger pack** | Larger carry capacity (only with carrying) |
| **Prospecting** | Reveals deposits on the minimap / a larger reveal radius around them |

- [ ] Same research system as WP-27 (`balance/research/*.tres`, per player, survives the center's destruction)
- [ ] Mining research costs resonance crystals itself: a deliberate investment

### D — Tests

- [ ] Mining interrupt, deposit depletion and respawn, currency sync, research paid with the new currency, vision of deposits
- [ ] Upgrade gating: below the threshold Crystal-only, above it both currencies; the host rejects an upgrade missing either one; no partial charge
- [ ] Each mining research changes the measured mining rate / yield / capacity

### Open decisions

- [ ] Carry until delivery (more tension, more work) or credit immediately?
- [ ] Deposit count / amount / respawn delay per player count
- [ ] Threshold level per building (proposal in the WP-27 research table discussion, 2026-11-30)
- [x] Walls need resonance crystals at high levels: **yes**, like every building except the Crystal Mine (decided 2026-11-30)
- [x] Crystal Mine upgrades need them: **no**, never (decided 2026-11-30)
- [x] Hunter use of resonance crystals: **out of scope for now** (decided 2026-11-30). The Hunter can only deny them (killing carriers, destroying dropped loads).

---

## WP-30 — Collectors (P2) — done 2026-12-26

**Owning docs:** `economy.README.md` §2.4, `research.README.md` §6. Built as a flying drone with its own Hub instead of walking NPCs, so it needs no pathfinding and cannot get stuck.

- [x] Researched in the Research Center (Mineral Collectors, tier 3), host-controlled round trip between Hub and deposits
- [x] **Own mining stays better:** the drone is slow, carries 4 Minerals and costs a lot
- [x] The Hunter can knock the drone out and gets Crystals for it; the load is lost (it does not drop)
- [x] Per-player limit = research level (1 / 2 / 3)
- [x] Visible to the Hunter only through vision
- [x] Tests: round trip, last smaller load, knock-out, rebuild time, limit
- [ ] Not done: research for speed / capacity / health

---

## WP-31 — Several Hunters: infection + starting Hunters by player count (P1) — infection landed 2026-12-29, starting Hunters open

**Owning docs:** `gameplay.README.md` (teams, win conditions), `project_architecture.README.md` (session). **Lands as:** CP-49.

Today dead Runners become observers, which is boring for them. The Hunter side should grow when the Runners lose.

- [x] **Infection:** a caught Runner respawns as a **Catcher**, a weaker Hunter (lower stats and growth, half the Crystals, but shop and levels like the Hunter; `balance/units/catcher.tres`, rules in `docs/gameplay.README.md` §3.4)
- [ ] **Starting Hunters by player count**, e.g. 1 Hunter up to 4 players, 2 from 5 (table in `balance/rules/match.tres`)
- [x] Catcher structures: what happens to a Runner's buildings and Research Center when he turns into a Catcher?
- [x] Win conditions with Catchers (several starting Hunters: open)
- [ ] Tower specializations: check whether splash / several targets are now worth adding (follow-up on WP-27)
- [x] Tests: infection on death, win conditions (`tests/session/infection_test.tscn`), host + client in two processes
- [ ] Tests: starting Hunter count table, win conditions, browser validation with a Runner turning into a Catcher in the other session

### Decisions (user, 2026-12-29)

- [x] The original Hunter dead. Win for the Runners: all Hunters including Catchers dead, or the original Hunter(s) dead? (Today's code ends on `living_hunter_ids().is_empty()`.)
- [x] For themselves, less than the Hunter. Do Catchers earn Crystals for the Hunter, for themselves, or not at all?
- [x] Destroyed. A converted Runner's structures: destroyed, neutral, or kept as obstacles?

---

## WP-32 — Hunter rework: skills per level (Q/W/E/R) + item shop (P0) — landed (commit 33e9a1c), checkpoint CP-50

**Owning docs:** `stats.README.md` (level-up), `economy.README.md` §4 (shop), `controls.README.md` (Hunter keys), `gameplay.README.md`. **Lands as:** CP-50. **Comes before** WP-27 … WP-29 curve work (decided 2026-11-30).

**Status 2026-11-30:** implemented and headless-tested; not playtested, no browser run (Node missing on the dev machine). The text below is the original planning; the authoritative, current numbers are in `docs/progression_rework.README.md` §3 (H-1 … H-23). Landed beyond the plan: skill pool of six (Plunder, Phase) with a loadout picked during the Runner preparation (H-17 … H-20), skill bar with rank pips / cooldown sweep, regeneration in its own selection-panel column, the sandbox Test panel (level, skills, no cooldowns, instant build), and the farm rate `+X/s` in the resource bar instead of world numbers (H-21). Keys for points: 1–4 while the popup is open (not Ctrl / Alt). The structure bounty and item prices 100 / 500 / 2500 (H-22 / H-23) landed with WP-33 (CP-51).

**Requirements: `docs/progression_rework.README.md` §3, §6, §7 (authoritative; exact skill / item / XP numbers).** Level-up choices keep the existing popup and compact `StatUpgradeCard` design (CP-36); a card is a skill rank instead of a random stat.

### Problem

Level-up cards (random stat picks with rarity) and the Item Shop (eight stackable stat items) both give the same thing: more stats. Two systems lead to one result, and neither changes **how** the Hunter plays.

### Direction (decided 2026-11-30)

Like League of Legends:
- **Levels decide what the Hunter can do:** skill points.
- **Crystals decide how strong he is:** items.

### A — Skills (Q / W / E / R)

| Key | Skill | Effect | A rank improves | Role in the core loop |
| --- | --- | --- | --- | --- |
| **Q** | Seek (exists, `balance/skills/seek.tres`) | Shows Runners on the minimap | Duration ↑, cooldown ↓ | Find Runners who are not bunkered |
| **W** | Sprint | Short movement burst | Duration / speed ↑, cooldown ↓ | Escape Tower fire, catch Runners, answer Frost |
| **E** | Breaker | One heavy strike, large bonus against structures | Damage ↑, cooldown ↓ | Break Walls quickly instead of long farming |
| **R** | Frenzy (ultimate) | A few seconds of more attack speed + lifesteal | Duration ↑, strength ↑ | The breakthrough moment; Wound is the Runners' answer |

- [x] Each level grants **1 skill point**. Basic skills (Q/W/E) have 5 ranks, the ultimate (R) has 3, unlocked at Lv 6 / 11 / 16. Max Hunter level 18 (1 + 17 points = 3 × 5 + 3).
- [x] Spending a point: a `+` on the skill slot, plus a hotkey (to decide, e.g. Ctrl+Q/W/E/R). Host-validated.
- [x] One `SkillDef` `.tres` per skill with per-rank tables (cooldown, duration, strength), following `balance/skills/seek.tres`
- [x] Skill bar in the selection panel (icons, rank pips, cooldown as a greyed clock sweep, `docs/guidelines/guidelines.md`)
- [x] Keys: Q / W / E / R are free for the Hunter. The W / C / T / H build keys only apply to Runners, and `A` stays attack-move.

### B — Base stats grow per level

- [x] Fixed growth per level (e.g. +HP, +damage, +regeneration) in `balance/units/hunter.tres`, replacing the random level-up cards
- [x] Remove: level-up cards with rarity, the upgrade popup (`hunter_upgrade_panel`), `balance/progression/hunter_level_up.tres`, and the `LUCK` stat if nothing else uses it (`StatBlock.Stat` is append-only, so keep the enum value)
- [x] Re-check the XP curve (`balance/progression/xp_curve.tres`, today ×1.35 per level → ~47k XP to Lv 18) against the new level cap

### C — Item shop: fewer, distinct items

- [x] Replace the eight stackable "+X stat" items with a few distinct items (proposal):

  | Item | Effect |
  | --- | --- |
  | Siege Hammer | More damage against structures |
  | Blade | More damage |
  | Armor | Defense |
  | Bloodthirst | Lifesteal |
  | Boots | Movement speed |
  | Vitality | HP + regeneration |

- [x] Each item has a few levels (price rises per level), keeping buy / sell neutrality (WP-23)
- [ ] Later: items that change skills (e.g. Sprint with 2 charges)

### D — Hunter power curve (input for the Runner curves)

**Finding 2026-11-30 (model, not playtested):** today's rule "1 XP per point of damage" feeds back on itself (more damage → more XP → higher level → more damage). With the proposed skills a farming Hunter would reach Lv 15 after ~2 min and Lv 18 after ~4 min. Proposal from the model (60 % of the time hitting structures):

| | Today | Proposal |
| --- | --- | --- |
| XP per damage to structures | 1.0 | 0.15 |
| XP per damage to Runners | 1.0 | 1.0 (hunting pays more than farming) |
| XP to next level | 100 × 1.35^(L−1) | 200 × 1.2^(L−1) |
| Crystals per damage | 0.2 | 0.05 |
| Item prices (3 levels) | 35–50, ×1.35 | 80 / 200 / 500 |

Result: Lv 6 at ~4.6 min, Lv 11 at ~10 min, Lv 16 at ~18 min; ~1,800 Crystals by 10 min, about what one Runner with Mine curve "M" can put into defense in the same time.

- [x] Derive damage per second, HP and Crystal income over time (farming vs. hunting) from A–C
- [x] Reference scenarios for WP-28 (time-to-kill vs. Towers, Walls under repair / Heal Tower)
- [x] Then tune the Runner curves (Mine "M", Wall, Tower, Heal Tower) against it

### E — Tests

- [x] Headless tests:
  - Skill points: one per level, ultimate only at 6 / 11 / 16, maximum ranks
  - Each skill's effect per rank
  - Host rejects invalid point spends
  - Base-stat growth per level
  - Shop buy / sell with the new items
- [ ] Browser validation: the Hunter levels up and spends a point in one session; the other session sees the effect (e.g. Sprint speed) → WP-37

### Open decisions

- [x] Exact numbers: `docs/progression_rework.README.md` §3 (CP-50)
- [x] Key for spending a skill point: 1–4 while the popup is open (CP-50)
- [x] Sprint: plain speed burst (H-10)
- [x] Frenzy: existing chance + amount model (H-12)

---

## WP-33 — Runner curves + structure rework (P0) — landed (merge ce71782), checkpoint CP-51

**Owning docs:** `economy.README.md` §2, `construction.README.md`. **Lands as:** CP-51. **Requirements:** `docs/progression_rework.README.md` §4. **After** WP-32, **before** WP-27.

- [x] Crystal Mine curve "M" (`mine_output_per_level` table; payback 60 s → ~170 s, rising every level)
- [x] Wall: cost ×1.6, HP ×1.2. The shield only comes from research (WP-27), so until WP-27 lands Walls have none.
- [x] Tower: cost ×1.6, +15 % damage per level. The four stat picks and `TowerPath` are removed. Plain `[T] Upgrade`.
- [x] Heal Tower: cost ×1.6, +15 % heal per level, one target. Heal picks, `HealPath` and the extra targets are removed. Plain `[H] Upgrade`.
- [x] Hunter base Health 160
- [x] `tests/balance/balance_curve_test`: Mine payback rises every level (A-1); Tower vs fresh Hunter time-to-kill (A-3)
- [x] Adjust the existing Tower / Heal Tower / building panel / economy tests to the removed picks
- [x] **Structure bounty** (H-22, decided 2026-11-30; raised to `round(15 + 0.3 × invested)` in `c4fae11`): originally 20 % of the Crystals invested in a structure when the Hunter destroys it; owner demolish within 10 s after a Hunter hit still pays; shown once as `+N` in the resource bar
- [x] **Item prices** 100 / 500 / 2500 (H-23), calibrated against the bounty model

**Status 2026-12-01:** landed (merge ce71782; `balance_curve_test`, `structure_bounty_test`). Mine payback 60 s (Lv 2) → 169 s (Lv 11); a fresh Hunter dies under one Lv 1 Tower after 13.0 s, before he breaks Wall + Tower (19.2 s). Deviations: Mine Lv 3 costs 65 (not 55) so payback rises every level (A-1); Walls have **no shield** until the Wall Shield research is wired (step 6). The WP-27 research data (`balance/research`, `src/research`, GameManager research state) is in but unwired. Not playtested.

---

## WP-34 — Hunter bot uses skills, skill points and the shop (P1) — landed (merge c23929c)

**Owning docs:** `gameplay.README.md` (bots). **Why:** the smoke test (host + 3 bots) and sandbox bot play do not exercise WP-32 at all while the bot ignores skills, points and the shop.

- [x] Spends skill points as they arrive (ultimate when it opens), via the client request path
- [x] Casts skills by situation (Seek when nothing is known, Sprint to close distance, Breaker before a hit, Frenzy in a fight, Plunder on structures, Phase on low HP), slot-based for any loadout
- [x] Walks to the Item Shop and buys the next affordable level when not fighting (prices from `ShopCatalog`, never hard-coded)
- [x] Deterministic brain test; the smoke run asserts the bot raised and cast a skill

**Status 2026-12-01:** landed (merge c23929c; `src/units/bot/hunter_bot_brain.gd`, `hunter_bot_brain_test`, docs `project_architecture.README.md` §9.1). The smoke run requires the bot to raise a skill over the network; casting is only reported (timing too variable to require). Open: shopping is only covered by the host-flow test (too few Crystals in the short smoke run); the walk to the shop is a straight line and can stick on Walls until WP-26 (gives up after 25 s).

---

## WP-35 — Readable Hunter skills: world effects + status icons (P1) — landed (merge f103f51)

**Owning docs:** `ui_audio.README.md`. **Why:** Runners must be able to react ("Breaker is charged — step away from the Wall"); today only Phase is visible.

- [x] Presentation-only effects on every peer from the replicated skill state: Sprint trail, Breaker weapon glow, Frenzy aura, Plunder sparkle, Phase shimmer; Seek stays caster-only
- [x] Small status icons above the Hunter's health bar for running effects
- [x] Cheap and quiet (no clutter, no per-frame allocations); deterministic test + rendered check

**Status 2026-12-01:** landed (merge f103f51; `src/skills/skill_effects.gd`, `skill_effects_test`, docs `ui_audio.README.md` §7). No cast sounds: SoundManager only plays global one-shots. Open: are the 18 px status icons readable at normal zoom (checked at 2.5×)?

---

## WP-36 — Open balance / design decisions after WP-32 (P1) — open

**Rebalance 2026-12-02 (CP-58, user decisions):** Crystal numbers ×10 for both sides ("bigger numbers look more impressive"), Hunter income ×2 on top (1.0 per damage), Mine maxed only after 15–20 min while other buildings are upgraded too, Wall / Tower / Heal Tower ×1.35 per level with max Lv 12. Analysis before the change: the Mine was maxed after ~10 min at 100 / s (≈ 30× the Hunter's farming income), Lv 20 cost 161k (Wall) / 484k (Tower) in total, and from Lv 5 on Lv 1 spam was 10–30× more efficient than upgrading.


- [ ] Bounty for killing a Runner (fixed amount? none — the kill already advances the match?)
- [ ] WP-28 A (farm loop limit) is mostly covered by the structure bounty: only the 0.05 per damage can still be farmed on repaired structures. Decide whether that small rate needs a cap at all.
- [ ] Recalibrate the item prices after the bounty lands, with real kill times (Wall / Tower / Mine HP vs Hunter DPS)

## WP-37 — Playtest round for WP-32 / WP-33 / WP-27 (P0) — open

Everything from 2026-11-30 is headless-tested and screenshot-checked only. Also collects the remaining editor / real-match checks from WP-16 E, WP-17 E, WP-18 D and the browser validations of WP-27 / WP-32.

- [ ] One real match (2+ players or player + bots): skill picker during the preparation, skill points / bar / popup, Plunder / Phase, shop levels, farm rate, bounty pop
- [ ] Browser validation (`python3 tools/validate.py` on a machine with Node), incl. WP-27 research isolation and WP-32 skill point sync
- [ ] Note balance feel (Hunter vs Tower early, income ratio) as input for WP-36

---

## WP-38 — Volcano map as the default arena (P0) — landed, checkpoint CP-54

**Owning docs:** new `docs/volcano_map.README.md`, plus `building.README.md` (obstacle layer, gate), `gameplay.README.md` (spawns), `vision.README.md`, `project_architecture.README.md`
**Lands as:** CP-54 (A–D). Pathfinding comes separately in WP-26 (CP-44).

**Status 2026-12-02:** landed. Owning doc `docs/volcano_map.README.md`. Deviations from the plan below:
- One knob instead of two: `RoleConfig.body_radius` (Runner 14, Hunter 28); sprite / weapon / name / health bar scale with `body_radius / 16`, no separate `visual_scale`.
- The derived terrain is generated by `tools/map_terrain.py` from the plateau / ramp shapes: a cliff **band** (80 px outside the rim, 120 px down under the south rim) instead of a hand-drawn CliffFace, ramp rails, gate posts, and the gate line as ramp metadata.
- Diagonal ramps (3, 4) have no straight row / column across them; their gate is a 4-connected **staircase** (consecutive cells share an edge, so one missing cell still leaves a 48 px hole). Gates: ramp 1 and 2 a row of 5, ramp 3 stairs of 7, ramp 4 stairs of 3.
- Found while checking: the minimap tiled its texture (`stretch_mode = 1`), invisible with the old lava texture; now scaled.
Verification: `tests/maps/arena_maps_test` (layers, bounds, free spawns / shop spot, placeable gate cells, flood-fill reachability for both bodies: open / all gates / one door), updated `lobby_and_selection_test`, `test_cp24_shop_scale.py`, `test_cleanup_dry.py`; rendered checks of the overlay, a sandbox overview and a gate with door. Not playtested; movement is still straight-line (WP-26).

**Follow-up 2026-12-02 (CP-59):** rescaled after feedback ("one Wall does not stop the Hunter"): map 3840×2560, 64 px cells, Runner r 22 / Hunter r 40, gates of 2 Walls with a door cell, plus mouse wheel zoom. The size table below is the first version; current values in `docs/volcano_map.README.md` §4.
- [ ] Mark the door cell (`VolcanoMap.gate_door`) in the game, e.g. a faint ground marker or a ghost hint while placing Walls near a ramp

### Goal and decisions (2026-12-02)

`assets/sprites/maps/volcano_map/` (`map.png` 1536×1024, ×4 → 6144×4096 world) replaces `game/maps/arena_plateau.tscn` as the default map. It has 4 plateaus with a ramp each, lava pools and a lava spire in the centre. Runners move up onto a plateau and seal the ramp mouth with Walls. Once sealed, the Hunter can no longer get in, but the Runners can get out.

- **Base door through size:** the Hunter becomes clearly bigger than a Runner. A straight Wall row with **one free cell** (48 px) is a door that only Runners fit through. A closed row stops everyone (the Hunter can still smash Walls).
- **Building:** anywhere free, lowland and plateau. Cliffs, lava and ramps are blocked automatically, because they sit on the `obstacle` layer.
- **Pathfinding:** WP-26 is pulled forward and extended with terrain (cliffs/lava).

### Size table

| | Today | New |
| --- | --- | --- |
| Build cell / Wall | 48 px (1×1) | unchanged |
| Runner body radius | 16 | **14** (28 px wide, passes a 48 px door) |
| Hunter body radius | 16 | **28** (56 px wide, does not pass a 48 px door) |
| Sprite scale | 0.24 for both | Runner ~0.21 / Hunter ~0.42 |
| Ramp mouths | – | 270–375 px ≈ 6–8 Walls in a horizontal row |

Known limitation: a diagonal "staircase" row with a gap leaves √2·48 ≈ 68 px. The Hunter fits through that (player mistake, documented).

### Starting state of the delivered scene

- `Artwork` has no texture. `map.gd` is not attached.
- All `Obstacles` sit on layer 1 "world": units (mask obstacle|building) and `PlacementValidator` ignore them, so nothing blocks.
- Cliffs are 16 px rim lines only, so the visible cliff face is walkable.
- The map centre (3072,2048) lies in `Hazard4` (lava spire), where the Item Shop currently spawns.
- The bounds are defined twice: `Unit.MAP_BOUNDS` (`unit.gd:12`) and `PlateauMap.world_bounds()`.

### A — Move the map into the game + single source of truth for bounds

- [x] `game/maps/volcano_map/volcano_map.{tscn,gd}` (from `map.gd`). `map.png` stays in `assets/sprites/maps/volcano_map/`. Remove the old copies in `assets/`.
- [x] `Artwork.texture = map.png`, attach the script
- [x] Content stays authored at 0..6144 × 0..4096. `match.tscn` instances the map at `(-3072, -2048)`, so the world stays centred on the origin.
- [x] `PlateauMap`: 6144×4096, `world_bounds() = Rect2(-3072, -2048, 6144, 4096)`. `Unit.MAP_BOUNDS` reads from it, leaving one definition.
- [x] `Obstacles/*` → `collision_layer = 2` (obstacle), `collision_mask = 0`
- [x] Map API:
  - `runner_spawn_positions()`
  - `hunter_spawn_position()`
  - `shop_position()`
  - `plateau_at()`
  - `ramp_at()`
  - `gate_cells(ramp)`
  - `terrain_obstacle_polygons()`

  `snap_to_grid` / `TILE_SIZE = 128` / `is_buildable` are dropped (`BuildGrid` 48 px is the only grid; building is allowed anywhere free).
- [x] Markers `Spawns/Hunter` and `ShopSpot` (south of the spire, clearance for the 3×3 shop)
- [x] `match.gd`:
  - `VolcanoMap` instead of `ArenaPlateau`
  - Item Shop at `shop_position()`
  - spawns from the markers, with the ring as a fallback
  - drop `EditorSpawnPreview` / `SpawnPoints`
- [x] Minimap texture → `map.png` (`ui/hud/minimap/`), check the 3:2 aspect ratio
- [x] Delete `arena_plateau.{tscn,gd}` and the tilemap tools that write it (`tools/build_plateau_tilemap.py`, `build_v2_tiles.py`, `extend_tileset_fix_arena.py`, `scrub_pink_and_replace_atlas.py`). Check them for other uses first.

### B — Align colliders with the art + make ramp mouths sealable

- [x] `tools/map_overlay.py`: plateaus / cliffs / ramps / hazards / gate cells / spawns on top of `map.png` → `build/reports/map_overlay.png`
- [x] Cliffs: one solid **CliffFace** polygon per plateau (rim → foot of the visible cliff face), rim closed apart from the ramp mouth
- [x] Ramps: side rails as collision (entry only from the bottom)
- [x] One `Gate` per ramp: a horizontal Wall row in 48 px grid cells, plus **gate posts** at both ends, so no gap remains between Wall and cliff
- [x] Check lava hazards against the art. Decorative rocks have no collision.

### C — Role-specific body size

- [x] `RoleConfig.body_radius` + `visual_scale` (`balance/units/runner.tres` 14, `hunter.tres` 28)
- [x] `Unit._ready` duplicates the `CircleShape2D`, because the shape in `unit.tscn` is shared. Scale the sprite / weapon / health bar / name / selection circle along with it.
- [x] Hunter `attack_range` about +12 (centre-to-centre distance). Check the `StructureMelee` / `RepairSkill` approach points against the larger radius.

### D — Tests

- [x] Headless `tests/maps/arena_maps_test.gd` (+ `scripts/test/arena_maps_test.ps1`):
  - obstacles on layer 2
  - bounds
  - shop spot outside every hazard
  - spawns free
  - gate cells placeable for Walls
  - **seal test:** gate fully built → Hunter and Runner circles are blocked from the ramp foot onto the plateau
  - **door test:** one gate cell free → Runner gets through, Hunter does not
  - **cliff test:** lowland → plateau outside the ramp is blocked for both sizes
- [x] Update existing checks:
  - `tests/session/lobby_and_selection_test.gd` (map node, bounds, spawns)
  - `tools/test/test_cp24_shop_scale.py`
  - `tools/test/test_cleanup_dry.py`
  - tests that place things at the origin, only if they load `match.tscn` / the map
- [x] Body size comes from `RoleConfig` and the shape is not shared (`balance_data_test`)

### E — Docs

- [x] `docs/volcano_map.README.md`: layout, coordinate system, layers, size table, gate / door, limitations (diagonal rows, no high-ground vision)
- [x] Update `gameplay` / `project_architecture` / `vision` / `ui_audio` / `controls` / `building` READMEs and `README.md`
- [x] `checkpoints.README.md`: CP-54

### Verification

- `godot --headless --import`
- every `scripts/test/*.ps1` runner + `smoke_test.ps1`
- `python -m unittest discover -v`
- check the overlay PNG
- sandbox quick-start (1 Hunter bot + 2 Runners) with screenshots:
  - map / minimap / camera
  - shop south of the spire
  - gate built
  - Hunter is stuck and smashes Walls
  - Runner goes through the door

### Order

A → B → C → D → E. After that, WP-26 with terrain (see the WP-26 addition).

---

## WP-39 — Hunter recovery: higher early regen + sanctuary at the shop (P0) — landed, checkpoint CP-55

**Owning docs:** `stats.README.md` (regeneration), `gameplay.README.md` (Hunter loop), `docs/volcano_map.README.md` (zone), `ui_audio.README.md` (zone visual)
**Lands as:** CP-55. **Depends on:** WP-38 A (`ShopSpot` marker / map API).

**Status 2026-12-02:** landed (A, B, C headless). Differences from the plan below: the zone belongs to the `ItemShop` (`SANCTUARY_RADIUS` = **300 px**, not 400: the map was rescaled in CP-59 and 300 keeps it off plateau 4); no status icon on the Hunter yet (the green regen numbers show the bonus); no sandbox timing run.

### Problem (2026-12-02)

The Hunter takes too long to recover after a fight. Current numbers (`balance/units/hunter.tres`): `max_health` 160, `health_regeneration` 3.0/s, `regen_delay_after_damage` 3 s, `regen_per_level` +0.25. That is **~53 s from 0 to full**, too long for the hunt rhythm, especially early in the match.

### Goal

Like the base in League of Legends: the Hunter has a **sanctuary** around the Item Shop in the map centre. While nothing is hitting him, he recovers much faster there. Outside it, he also regenerates noticeably faster early on than he does today.

### Decisions (user, 2026-12-02)

- Hunter base regen is **doubled**.
- At the shop the Hunter recovers **about 10× as fast**, so he is full again within a few seconds.
- **HP only**: no effect on skill cooldowns.
- **Runners** get no bonus in the zone.
- **No building** inside the zone (Runners cannot deny the sanctuary).
- **The Hunter bot does not walk to the shop on purpose** to heal. It only gets the bonus when it happens to be there (e.g. while shopping, WP-34).

### A — Double base regen

- [x] `hunter.tres`: `health_regeneration` 3.0 → **6.0**/s (Lv 1: 160 HP in ~27 s instead of ~53 s)
- [x] Double `regen_per_level` along with it (0.25 → 0.5), so the "double" holds at every level. Check against the HP curve (`health_per_level` 22) so it does not overshoot later.
- [x] Balance only in `.tres` (no numbers in code)

### B — Sanctuary zone around the shop (×10 regen)

- [x] ~~Zone in the map~~ Zone on the `ItemShop` (`sanctuary_contains` / `sanctuary_zones`), 300 px. Original: `Sanctuary` (circle) at the `ShopSpot`, radius about 400 px (proposal; check against the spire / lava). Read it through a map API such as `sanctuary_contains(pos)`.
- [x] New balance value `RoleConfig.sanctuary_regen_multiplier` (Hunter **10.0**, Runner 0 / not set). Lv 1: 6 × 10 = 60 HP/s → 160 HP in **~3 s**. Scales with level and items, because the multiplier acts on the final regen value.
- [x] Host-authoritative in `Unit._regen`:
  - inside the zone **and** out of combat → `regen × sanctuary_regen_multiplier`
  - out of combat means the existing gate: `_since_damage ≥ regen_delay_after_damage` (3 s)
  - any hit stops the bonus, then the normal delay runs
- [x] **Building ban:** `PlacementValidator` / `ConstructionManager` reject footprints that overlap the zone (host-validated; the ghost shows them as invalid)
- [x] Floating numbers go through the existing `Kind.REGEN` batching, so there is no spam
- [x] Visual: subtle ring on the ground around the shop (`ItemShop._draw`).
- [ ] Open: a small status icon on the Hunter while the bonus is active (reuse `skill_effects` status icons).

### C — Tests

- [x] Headless (injected delta), `tests/shop/item_shop_test` `_test_sanctuary_regen`:
  - Hunter outside the zone → 6/s
  - inside the zone without damage → 60/s
  - right after a hit → nothing until 3 s have passed
  - Runner in the zone → no bonus
  - full HP → no overheal
- [x] Building ban (`_test_sanctuary_blocks_building`): a footprint inside / at the edge of the zone is rejected, one outside is allowed. The client request is also rejected by the host.
- [x] Balance data test (`stat_calculation_test`, `test_cp23_seek_build.py`): regen 6.0, regen_per_level 0.5, multiplier 10 loaded from `.tres`
- [ ] Sandbox: damage the Hunter, move it to the shop, measure the recovery time (log / screenshot)

### Open

- [ ] Fix the zone radius once the colliders are aligned with the art (WP-38 B)

---

## WP-40 — Close the Item Shop with a right click (P1) — landed, checkpoint CP-56

**Owning docs:** `controls.README.md` (shop), `ui_audio.README.md` (Item Shop panel)
**Lands as:** CP-56. Small, independent of WP-38 / WP-39.

### Problem (2026-12-02)

A right click should close the Item Shop, like the "Leave" button and Esc do.

- `ui/hud/item_shop_panel/item_shop_panel.gd:74-78` has RMB → `close_shop()`, but only in `_unhandled_input`.
- **RMB on the panel itself:** the panel uses `MOUSE_FILTER_STOP`, so the GUI consumes the click and `_unhandled_input` never sees it.
- **RMB in the world:** the click is very likely consumed first by the unit / selection's move command (`unit.gd` / `selection_manager.gd`), so the shop stays open.

### Tasks

- [x] RMB on the panel: handle it in `_gui_input` (or `_input` while `visible`) → `close_shop()` + `accept_event()`
- [x] RMB in the world while the shop is open: **close the shop and run the move order** (decided 2026-12-02, LoL feel: "walk away from the shop"). The click is **not** marked as handled, so the normal move order still runs.
- [x] Implement this together with the dock panel from **WP-41**: once the panel is no longer modal (no full-screen `Dim`), the world click reaches the world anyway.
- [x] The RMB that **opens** the shop (RMB on the shop entity) must not close it again right away, because it is the same press event.
- [x] Esc and the "Leave" button stay as they are

### Tests

- [x] Headless UI test: shop open → simulated RMB press on the panel → closed; RMB in the world → closed **and** the unit has a move order; RMB to open → stays open
- [x] Docs: `controls.README.md` shop section

---

## WP-41 — Slim, non-modal dock panels for Research Center and Item Shop (P1) — landed, checkpoint CP-57

**Owning docs:** `ui_audio.README.md` (HUD layout), `controls.README.md` (open / close), `research.README.md`, `selection_panel.README.md`
**Lands as:** CP-57. Includes WP-40 (RMB close).

**Status 2026-12-02:** landed together with WP-40. New: `ui/hud/widgets/hud_dock.gd` (left column 16–376 px × 136 … bottom −222, one dock at a time, moves to x 288 while the sandbox chrome column is visible), `ui/hud/widgets/upgrade_row.gd` (340×48 row, same setter API as `StatUpgradeCard`; the level-up popup keeps the cards). Shop: no dim, closes on world LMB / RMB (RMB still moves), RMB on the dock, Esc, ×, walking out of reach. Research: opens on selecting exactly one own center (or `[E]`), closes on any other selection, Esc, RMB on the dock, ×; "Close" button replaced by a small ×. Test `tests/hud/hud_dock_test` (real input through `Viewport.push_input`); `integration_test.cmd` 50 passed / 0 failed / 4 skipped; rendered check of both docks at 1920×1080. Not playtested. `HunterLoadoutPanel` stays modal for now.

### Problem (2026-12-02)

Both panels are **modal overlays**:
- a full-screen `Dim` (`ColorRect`, `MOUSE_FILTER_STOP`) swallows every world click
- centred `Frame` 820×700 (shop) / 820×500 (Research)
- cards 200×260 (`stat_upgrade_card.tscn`)

The panel covers half the screen, you no longer see what is happening, and you always have to close it explicitly ("Done" / "Leave").

### Mechanic (proposal, StarCraft / LoL style)

**1. Dock instead of overlay.**
- Both panels become a narrow **side dock on the left** (free space: the minimap only sits bottom-left, the BuildingPanel bottom-right, the SelectionPanel bottom-centre):
  - about 360 px wide
  - from below the top bar down to just above the minimap
- **No `Dim`.** The world stays visible and clickable; only the dock itself takes mouse input.
- Edge scroll / world clicks over the dock are already blocked by `gui_get_hovered_control()` (`match_camera.gd:143`).

**2. Compact cards.** `StatUpgradeCard` gets a `compact` layout (row about 340×48, small tile):
- icon about 36
- name + level pips
- one effect line
- cost on the right (green = affordable)

The full description moves into the tooltip. Shop tabs Buy / Inventory and Research tabs Tower / Base / Character stay as small tab buttons at the top of the dock.

**3. Research = context of the selection** (no separate "open" any more):
- The Research dock is **bound to the selection**:
  - while exactly one own Research Center is selected, its dock is shown (also right after building / selecting it)
  - **as soon as the selection changes** (other unit, other building, LMB into empty space, own unit via `F` / selection hotkey), it disappears without any "Done"
- It also closes when the centre is destroyed (already exists), on Esc, and on RMB on the dock.
- The existing R / button path in the BuildingPanel stays as a "re-open" for an already selected centre.
- A running research keeps running in the background. Progress stays visible in the SelectionPanel / world (as it does today).

**4. Shop = context of the location** (LoL):
- RMB on the shop (in range) opens the dock, as it does today.
- It closes on:
  - **RMB in the world** → close + move (WP-40)
  - **LMB into the world / on another entity** → close + normal selection
  - Esc
  - "Leave"
  - **automatically when the own unit leaves `ItemShop.interaction_reach()`**: walking away closes it, no button needed
- Buying works as before (range check on the host stays).

**5. One shared helper.**
- `ui/hud/widgets/dock_panel.gd` (or a base scene):
  - left dock layout
  - no dim
  - `close_requested` signal
  - Esc / RMB-on-dock handling
- Each panel only defines its **close condition** (`selection changed` vs `out of reach`).
- `HunterLoadoutPanel` (also has "Done") stays modal for now. Check later whether it should follow the same pattern.

### Tasks

- [x] `DockPanel` helper + layout constants (width, top / bottom inset against the top bar and minimap, resolution-safe at 1280×720)
- [x] `ItemShopPanel` on `DockPanel`:
  - drop `Dim`
  - compact cards (6 columns → 1 column list, or 2 columns of small tiles)
  - auto close when out of range
  - LMB / RMB in the world closes (RMB + move, WP-40)
- [x] `ResearchPanel` on `DockPanel`:
  - drop `Dim` and the "Done" button
  - visible while exactly one own Research Center is selected
  - listens to `SelectionManager` selection changes
- [x] `StatUpgradeCard.compact` layout (WP-22 card stays one component; the large layout remains for level-up)
- [x] The opening RMB / LMB must not close the dock again in the same event
- [x] No overlap with the BuildingPanel / SelectionPanel / sandbox Tests panel / settings gear (re-check the WP-20 dock constants)

### Tests

- [x] Headless UI:
  - Research: select centre → dock visible; select a unit / LMB empty space → gone; centre destroyed → gone
  - Shop: open → RMB in the world → closed + move order; LMB on a unit → closed + selected; unit leaves the reach → closed; RMB to open → stays open
  - No `Dim` node any more / world click outside the dock reaches the world
- [x] Layout check at 1280×720 and 1920×1080: dock does not overlap minimap / BuildingPanel / top bar (screenshot via sandbox / Playwright)
- [x] Adjust existing research / shop tests that press "Done" / "Leave"

### Open decisions

- [x] **Dock on the left**, like the League of Legends shop (decided 2026-12-02)
- [x] **Rows like Research, but smaller tiles** (decided 2026-12-02): compact rows about **340×48** instead of 64, icon about 36 px, name + level pips on one line, effect line in small type, cost on the right. The same compact size for Research, so both docks look the same.

---

## WP-42 — Tower on two tiles with upright art (P2) — open

**Owning docs:** `construction.README.md` (Tower), `building.README.md`, `volcano_map.README.md` §4 (size table)

### Problem (2026-12-02)

- The Tower takes 2×2 build cells (`balance/buildings/tower.tres` `footprint = Vector2i(2, 2)`), but its art (`assets/sprites/buildings/tower_128/`) covers only part of that footprint.
- Since CP-60 the dark footprint plate shows the real solid area, but the Tower still looks too wide and squat for the space it blocks.

### Goal (user, 2026-12-02)

- The Tower uses only **two** tiles instead of four.
- The sprite is reworked to be **more upright**: a tall, narrow tower that fills its two tiles.

### Tasks

- [ ] Decide the orientation: 1×2 (one wide, two tall) is the natural fit for an upright sprite. Confirm with the user.
- [ ] Change `footprint` in `balance/buildings/tower.tres`.
  - Check the placement anchor / ghost for a non-square footprint (`BuildGrid.positive_footprint`, `BuildGhost`, `PlacementValidator`).
  - Check the collider and the CP-60 footprint plate.
- [ ] New upright sprite set for all levels / colours (`tower_128/tower_*`), plus a matching icon in `BuildingIcons`.
  - Anchor the art so its base sits on the footprint; it may stick out above it.
- [ ] Projectile spawn point, range ring centre, health bar and level badge positions for the new shape.
- [ ] Re-check gates: a Tower in a ramp gate now blocks a different area (`tools/map_terrain.py` only assumes Walls).
- [ ] Tests: footprint / placement in `build_grid_logic_test` or `building_economy_test`; rendered check of a row of Towers (no false gaps).
- [ ] Docs: `construction.README.md`, `volcano_map.README.md` §4.

---

## WP-43 — Seek reveals a clicked area instead of arrows (P1) — landed, checkpoint CP-62

**Owning docs:** `progression_rework.README.md` §3.2 (Seek row), `controls.README.md` §1.5, `minimap.README.md` §2.2.1, `vision.README.md`

**Status 2026-12-02:** landed. Decisions taken while building it: no cast range (any spot on the map), minimap clicks cast too, the reveal ignores cliff levels, radius 250 … 350 px by rank with the old durations / cooldowns, the bot scouts the plateaus in turn. Headless-tested + one rendered check (sandbox, Hunter in the lowland revealing plateau 1); not playtested.

### Problem (2026-12-02)

- Today Seek (`Q`) shows the casting Hunter direction arrows on the minimap towards **every** living Runner for 6–10 s (`src/skills/seek_skill.gd`, `SeekPresentation`). That tells him where all Runners are, with no aiming involved.

### Goal (user, 2026-12-02)

- Seek no longer shows arrows. Instead, the Hunter clicks a spot and a **small area around the click is revealed** for a short time.

### Tasks

- [x] Targeted cast: `Q` arms Seek, the next LMB on the world (and on the minimap?) picks the spot; Esc / RMB cancels. Show the reveal radius at the cursor while armed.
- [x] Host-validated cast with the target position (cooldown, rank). Decide whether the target needs a maximum range.
- [x] Reveal: a temporary vision source at the target for the Hunter's team (`VisionSystem` source with radius + duration), caster-only like today. Decide whether it ignores terrain levels (vision.README §3.1); a reveal over a plateau is probably the point.
- [x] Balance in `balance/skills/seek.tres`: radius, duration, cooldown per rank (replace the 6–10 s arrow window).
- [x] Remove the arrows (`SeekPresentation`, host-pushed positions, minimap arrow drawing) and their tests.
- [x] Hunter bot (`HunterBotBrain`): cast Seek on a target (e.g. last-known Runner area or a plateau) instead of a plain cast.
- [x] Skill card / tooltip text and icon.
- [x] Tests: cast with a target, only that area becomes visible, only for the Hunter, ends after the duration; bot still casts it.
- [x] Docs: `progression_rework.README.md`, `controls.README.md` §1.5, `minimap.README.md` §2.2.1.

---

## Suggested next milestones

Compare against `checkpoints.README.md` (first milestone = session skeleton ≈ done).

```text
Milestone A — Fight and finish
  WP-01 core melee / elimination / hunter bot / attack-move / chains  ✅ landed (CP-08 / CP-14)
  Remaining: hitboxes, ranged/magic, combat tuning
  WP-09 floating hit / heal numbers ✅ landed (CP-18; MoveClickMarker-style FloatingNumber)
  WP-18 Hunter structure melee polish + floating numbers ✅ (headless-tested since CP-34; real match → WP-37)
  WP-11 Hunter sword swing ✅ (CP-31); optional impact flash open
  WP-13 Bigger centered world health bar + name + level rhombus + HP tick lines
  WP-15 Skins / shaders / movement animations

Milestone B — Build and earn
  WP-02 Construction: grid foundation ✅ (CP-11); match-integrated build UI + Wall / Tower / Crystal Mine ✅ (CP-15)
  WP-03 Economy: Runner mine ticks + spend ✅ (CP-15); hunter damage income ✅ (0.05 / damage since CP-50); Hunter Item Shop ✅ (CP-24 / CP-50); passive shop income open (decide in WP-36)
  CP-23 — Hunter Seek + build hotkeys W/T/C/D + type multi-select + one mine ✅ (code-reviewed; offline Python)
  WP-16 — economy rebalance + crystal HUD ✅ A/B; tower projectiles ✅ C (reviewed);
         wall shield + runner repair + hunter damage income ✅ D (reviewed);
         docs ✅ E; headless-tested since CP-34; real match → WP-37
  WP-14 Player XP / levels + violet portrait XP ring ✅ (CP-19 / CP-50)

Milestone C — Command and HUD
  WP-04 World selection ✅ (CP-09); selection strip ✅ (CP-10); camera drag / edge-scroll ✅ (CP-14)
  WP-17 — HUD overhaul — HudMode + building selection + Runner A-destroy ✅ A–C (code-reviewed);
         docs ✅ D; headless-tested since CP-34; real match → WP-37
  Remaining: cursors / SelectionPanel context-action buttons (upgrades/destroy stay on BuildingPanel for now)
  WP-10 In-game chat
  Hunter Item Shop buy/sell ✅ (CP-24); passive shop income still open

Milestone D — Fog and map awareness
  WP-05 Vision doc + FoW + last-known structures + fogged minimap ✅ (`vision_test` green in the integration test);
         configurable minimap structure icons still open; sandbox FoW toggle is WP-06
         live minimap + command clicks ✅ (CP-10 / CP-14)

Milestone F — Feedback batch 2026-11-28 (see section above)
  WP-23 defense formula + shop price scaling        → CP-29 ✅
  WP-20 Tests/Settings overlap, audio popup, F cam  → CP-26 ✅
  WP-19 grid pathfinding around structures          → reverted
  WP-21 build panel [Hotkey] Name + inline confirm  → CP-27 ✅
  WP-22 unified StatUpgradeCard (level-up + shop)   → CP-28 ✅
  WP-24 Heal Tower                                  → CP-30 ✅
  WP-11 Hunter sword swing                          → CP-31 ✅

Milestone G — Map and movement (decided 2026-12-02)
  WP-38 Volcano map as the default arena: map in game/maps, obstacle layer, gates,
        Runner 14 / Hunter 28 body radius (base door)                            → CP-54 (landed)
  WP-26 lightweight pathfinding (straight first, A* only when blocked)  → CP-44 (landed)
        + static terrain mask for cliffs / lava                                  → CP-44 (landed)
  WP-39 Hunter recovery: regen ×2 + sanctuary at the shop (×10 regen out of combat,
        no building in the zone, like a LoL base)                                → CP-55 (open)
  WP-40 Close the Item Shop with a right click (panel + world)                  → CP-56 (landed)
  WP-41 Slim, non-modal dock panels (Research = context of the selection,
        shop = context of the location, no Done / Leave needed)                  → CP-57 (landed)

Milestone H0 — Hunter rework (first, decided 2026-11-30)
  WP-32 Hunter skills per level (Q/W/E/R) + distinct shop items + power curve          → CP-50 (landed)
  WP-33 Runner curves (Mine "M", Wall / Tower / Heal Tower per level), picks removed,
        structure bounty + item prices                                                → CP-51 (landed)
  WP-34 Hunter bot uses skills / points / shop                                         → CP-52 (landed)
  WP-35 readable Hunter skills: world effects + status icons                           → CP-53 (landed)
  WP-36 open balance decisions (Runner-kill bounty, farm cap, price recalibration)     → (open)
  WP-37 playtest round + browser validation                                            → (open)
  Requirements specification: docs/progression_rework.README.md

Milestone H — Research and leaving the base (design direction 2026-11-30)
  WP-27 Research Center + research tree (Tower specializations, Wall shield, Heal Tower) → CP-45 (landed)
  WP-28 farm loop limits + early balance Tower vs Hunter                               → CP-46 (open)
  WP-29 resonance crystals + deposits, higher Tower/Heal Tower levels need them,
        mining research                                                                → CP-47 (open)
  WP-30 collector NPCs                                                                 → CP-48 (open)
  WP-31 several Hunters: infection + starting Hunters by player count                  → CP-49 (open)

Milestone E — Hardening
  WP-06 Sandbox basics / reset / log / hunter bot ✅; deeper tools still open
  WP-07 Layout cleanup (partial)
  WP-08 CI / export (local `integration_test.cmd` incl. Web export ✅ CP-34; hosted CI open)
  WP-12 DRY / redundancy cleanup (no behavior changes)
```

---

## Explicitly out of initial scope (keep parked)

From `project_architecture.README.md` §7.4 — do not pull these into active packages unless goals change:

- Public matchmaking
- Accounts / ranked play / persistent profiles
- Complex lobby browser
- Dedicated public infrastructure
- Final art / polished production UI (placeholders remain OK)
