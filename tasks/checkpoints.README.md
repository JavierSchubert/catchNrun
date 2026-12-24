# Checkpoints — Implemented

Status of work that already exists in the repository, relative to `docs/` and the first milestone in `docs/instructions.README.md`.

Use this file together with `working_packages.README.md` to compare done vs open work.

Last reviewed: **2026-12-02** (progression rework CP-45, CP-50 … CP-53, HUD docks CP-56 / CP-57, build raster CP-60 and fog / minimap fixes CP-61, headless-tested in Godot 4.7.2; full `integration_test.cmd` green; not playtested).

---

## How to read this file

| Status | Meaning |
| --- | --- |
| Done | Behavior exists and matches the owning doc for the scoped milestone |
| Partial | Present but incomplete vs the full doc |
| Scaffold only | Enum, field, folder, or config exists without gameplay behavior |

---

## Changelog (when)

| Date | Checkpoint / scope | What landed |
| --- | --- | --- |
| 2026-11-19 | Tasks folder created | Initial `checkpoints.README.md` + `working_packages.README.md` audit of existing session/multiplayer skeleton (CP-01 … CP-07 as of that audit) |
| 2026-11-19 | **CP-08** Basic melee combat | Health component; host melee; Hunter 25 / Runner 0 damage; hunter bot chase+attack; elimination → observer; `Phase.ENDED` win/loss |
| 2026-11-19 | CP-03 / CP-04 / CP-05 / CP-06 updates | Match end + observer; free edge-scroll camera + `C` center; runtime HP/damage stats; hunter-bot hunt behavior; melee test scene |
| 2026-11-19 | CP-04 move feedback | Right-click ground shows a short tweened move-click ring (`src/fx/move_click_marker.gd`) |
| 2026-11-19 | CP-04 move marker tests | Headless FX test + runner: `tests/fx/move_click_marker_test.tscn`, `scripts/test/move_click_marker_test.ps1` |
| 2026-11-20 | CP-03 / CP-04 unit presentation and map | Selectable Runner/Hunter sprites; shared inherited Unit scene with health bars sized to sprites; lava map; units clamped inside map bounds; circular collision shapes smaller than sprites; camera zoom factor 5.0 (configurable) and edge margin 300; session presentation tests |
| 2026-11-20 | CP-04 camera zoom configuration | Removed the match-scene zoom override so the exported `zoom_factor` in `match_camera.gd` controls the camera; default is now 1.0 and changes apply directly to `Camera2D.zoom` |
| 2026-11-20 | **CP-09** Entity selection | Left-click / drag-box selection; hover + selected circles (green own / blue runner team / red hunter); own-group control gating; priority resolver + headless test |
| 2026-11-20 | **CP-10** Selection panel + minimap HUD | Bottom selection strip (circular portrait + stats); bottom-left minimap with lava map asset + unit pixels; `C` always centers on own unit |
| 2026-11-20 | **CP-11** Grid building foundation | `building.README.md`; physics layers; BuildGrid / PlacementValidator / Building footprint=hitbox; interactive + headless construction tests |
| 2026-11-21 | **CP-12** UI, audio, settings, camera padding | `SettingsManager` / `SoundManager`; Music+SFX buses; persistent playlist; settings dock on every scene; lobby ENet-only UX; sandbox chrome layout; `MatchCamera.bound_padding` (zoom-aware overscroll) |
| 2026-11-21 | **CP-13** Editor-preview scenes + style resources | Match HUD / selection panel / minimap / lobby / role selection as `.tscn` shells; shared `ui/styles/*.tres` StyleBoxes; unit default sprites in Hunter/Runner scenes; arena props + spawn gizmos; optional `ui/widgets/ui_kit/ui_kit.tscn` |
| 2026-11-21 | CP-03 / CP-04 / CP-10 camera + minimap UX | Center spawn ring (`PlateauMap.spawn_ring_positions`); viewer-relative minimap colors; camera frustum + LMB jump on minimap; no edge-scroll over UI; no auto-recenter on eliminations / roster noise |
| 2026-11-21 | CP-10 selection panel combat HUD | Fixed-size panel; clean stat icons; 2×3 combat grid; health bar + regen; empty = grey box + empty ring |
| 2026-11-21 | CP-02 networking cleanup | Removed `addons/godotsteam` and all Steam lobby / invite paths; `NetworkManager` is ENet-only |
| 2026-11-22 | **CP-14** Attack UX, chains, camera, sandbox | Right-click attack (red ring); A+LMB attack-move; Shift+RMB green move chain; Shift+A+LMB red attack-move chain (mixable); chain path outranks in-range auto-attack; minimap RMB / Shift+RMB / A+LMB / Shift+A+LMB; MMB camera drag; faster edge-scroll (`camera_speed` 1600, `edge_margin` 48); sandbox Reset fixed (deferred lobby + null-safe multiplayer); scrollable GameLog panel |
| 2026-11-25 | **CP-15** Match-integrated construction + Crystal economy | Bottom-right build UI (`ui/hud/building_panel/`) with clickable per-structure icons, grid ghost preview, Upgrade / Destroy for owned selection; `ConstructionManager` (host-authoritative build/upgrade/destroy RPCs + `BuildingSpawner`); data-driven `BuildingDef` (cost/HP/build-time scale with level) backing Wall / Tower / Crystal Mine scenes sharing one `Building` script; non-instant construction with a replicated progress bar; `EconomyConfig` + `GameManager` Crystal balance (`crystals_for` / `try_spend_crystals` / `grant_crystals`, reset to 1,000,000 each match); Crystal Mine ticks owner income (`2^(level-1)` per docs/economy.README.md); Tower auto-attacks Hunters in range; Hunter melee now also damages attackable buildings; Walls (and all structures) physically block unit movement (`Unit` collision mask); headless `tests/construction/building_economy_test` + interactive `tests/construction/building_system_playground`. *Balance superseded by CP-16 (20 starting Crystals, mine `2 * 2^(level-1)`).* |
| 2026-11-26 | **CP-16** Crystal rebalance, Tower projectiles, Wall shield, Runner repair (WP-16 A–D) | **Code-reviewed only — not yet run in Godot.** Starting Crystals 20; costs Mine 16 / Wall 8 / Tower 24 ×1.8 per level, max Lv 11 / 20 / 20; mine 2 → 2048; Hunter earns 0.2 Crystals per applied damage (both melee sites); top-center Crystal HUD for both roles with `+X/s`; Tower on `StatSheet` with homing projectiles and one of four stat picks per upgrade (applied on completion); Wall shield from Lv 15 via `ShieldComponent` + `Building.apply_damage()`; Runner `repair` skill (RMB own damaged structure); headless `tower_projectile_test` / `repair_skill_test`, interactive `tower_combat_playground` / `wall_repair_playground`; economy / construction / controls / stats / building docs updated |
| 2026-11-26 | **CP-17** HUD overhaul (WP-17 A–D) | **Code-reviewed only — not yet run in Godot.** Layout unchanged (minimap BL / SelectionPanel BC / BuildingPanel BR ~300×360); `HudMode` mutual exclusion (`UNIT_BUILD` vs `BUILDING_MANAGE`); Building `SelectionCircle` + OWN-tier resolver; SelectionPanel building info; Destroy via BuildingPanel + `_server_destroy` `_can_build`; Runner A+LMB own-building destroy; Hunter RMB `_request_attack_building`; shared `stat_icon_row`; controls / selection_panel / construction / ui_audio / architecture docs updated |
| 2026-11-26 | **CP-18** Hunter structure attack + floating numbers (WP-18 A–C / WP-09) | **Code-reviewed only — not yet run in Godot.** `StructureMelee` footprint reach / approach; `AttackController` building range; Hunter chase / attack / stuck-clear / bot target buildings; building attack flash; `FloatingNumber` (DAMAGE/CRIT/LIFESTEAL/REGEN → white/yellow/green, rise+fade, MoveClickMarker-style `spawn` / `spawn_on`) wired from melee, lifesteal, regen, tower hits; controls / WP docs updated |
| 2026-11-26 | **CP-19** Hunter XP + portrait XP ring (WP-14) | **Code-reviewed only — not yet run in Godot.** `XpProgress` (`BASE_XP=100`, `GROWTH=1.35`); host `Unit.level`/`xp` + MultiplayerSynchronizer; Hunter 1 XP per applied melee damage (units + buildings); overflow level-ups; no level-up stat rewards yet; `PortraitXpRing` matching-thickness grey rings + dark band + violet CCW fill from 12 o'clock; overlapping LevelBadge; Runners fixed Lv1 full violet; buildings structure level on badge / empty XP band; empty selection grey frame only; SelectionPanel stats Body separation 28; no “Lv N” beside health bar; sandbox **XP +50**; docs + `tools/test/test_wp14_xp.py` |
| 2026-11-26 | **CP-20** HUD / combat presentation polish | **Code-reviewed only — not yet run in Godot.** Sandbox Stats panel (crit / LS / damage / regen / reset); Shift-chain build placement; larger health bars / selection + build UI; HP bars hide when full except player units (`HealthBar.show_when_full`); blue crystal mine floating numbers (`FloatingNumber.Kind.CRYSTAL`); plain RMB move outranks auto-attack (cancel polish) |
| 2026-11-26 | **CP-21** Hunter level-up rewards and Luck | Hunter gains one queued reward offer per XP level, including overflow levels; host rolls three distinct stat options with randomized ranges and Basic/Advanced/Rare/Legendary rarity multipliers; Luck shifts rarity odds and is upgradeable and visible in the stat strip; host validates the Hunter's selection and replicates chosen bonuses; max-health rewards also restore the same amount of health; bottom-right three-card HUD uses blue/green/violet/gold rarity-tinted cards; stats and checkpoint docs updated; focused roll tests added. Godot executable was unavailable for runtime tests. |
| 2026-11-28 | **CP-22** Hunter opening balance adjustment | Reduced starting Hunter melee damage from 25 to 22.5 and attack speed from 1.333 to 1.25 attacks/sec (interval 0.75s to 0.8s), lowering opening sustained damage by about 16%; movement, health, and level-up progression are unchanged. Stats documentation updated. |
| 2026-11-28 | **CP-23** Hunter Seek + Runner build hotkeys / multi-select | **Code-reviewed only — not yet run in Godot.** Hunter Seek skill (30s CD / 10s minimap direction arrows, Q + skill button); Runner build hotkeys W/T/C (context-sensitive C vs camera); Destroy `D`; double-click type-select own buildings + mass upgrade/destroy; one Crystal Mine per player; confirmed Hunter damage→crystals already wired (WP-03 checkbox); docs + `tools/test/test_cp23_seek_build.py`. |
| 2026-11-28 | CP-23 follow-up (regen / tower / icons) | Hunter out-of-combat regen delay; Tower base damage / upgrade tuning; shared stat/skill icons on level-up and Seek/Repair; Seek RPCs skip disconnected peers. |
| 2026-11-28 | **CP-24** Map Scale, HP Bars, Crystal Icon + Central Item Shop | **Code-reviewed only — not yet run in Godot.** Map 40×28 tiles (5120×3584); `CELL_SIZE` 48; unit/building HP bars raised above sprites; `BuildingIcons.crystal_icon` uses `crystal_currency_128.png`; central `ItemShop` (3×3, `shop_128.png`) with RMB open, Hunter buy/sell catalog (`ShopCatalog` → `StatModifier`, 100% Crystal refund); HUD `ItemShopPanel`; hunter spawn off-center; docs + `tools/test/test_cp24_shop_scale.py`. |
| 2026-11-28 | Safe cleanup (WP-07 / WP-12 subset) | Empty legacy dirs removed; unused WASD/attack input dropped; dead `item_weapon.gd` + unused `arena_plateau2.tscn` removed; `SelectionQueries` for selection/issue/local-unit; shop/seek/upgrade process tighten; icon fallback caches; stale WP/CP checkboxes synced; `tools/test/test_cleanup_dry.py`. |
| 2026-11-28 | **CP-26** HUD quick fixes (WP-20) | **Headless-loaded in Godot 4.7.2; not visually checked.** Sandbox Tests / Stats / SandboxControls right edge `SettingsMenu.DOCK_RESERVED_RIGHT` (−100) clear of the gear; audio overlay left of the gear; `F` tap = center, hold = follow; `C` removed as camera key; `test_wp20_hud.py` |
| 2026-11-28 | **CP-27** Build panel rework (WP-21) | **Headless-tested in Godot 4.7.2; not visually checked.** `HotkeyActionButton` (`[Hotkey] Name` + icon + cost) for Wall/Tower/Mine/Heal Tower/Upgrade/Destroy/Yes/No/picks; inline "Are you sure?" Y/N confirm replaces `ConfirmationDialog`; tower picks 1–4 direct; AI art slots + `assets/sprites/buttons/ai/PROMPTS.md`; `building_panel_wp21_test` + `test_wp21_build_panel.py` |
| 2026-11-28 | **CP-28** Unified stat upgrade card (WP-22) | **Headless-tested in Godot 4.7.2; not visually checked.** `StatUpgradeCard` 200×260 for level-up (color-only rarity, big `+X`, `(X – Y)` range) and shop (scaled cost + `Lv N`); `StatIcons.format_bonus`; `stat_upgrade_card_test` + `test_wp22_cards.py` |
| 2026-11-28 | **CP-29** Defense fix + shop scaling (WP-23) | **Headless-tested in Godot 4.7.2.** Defense `raw * K / (K + def)` (`K` 100 in `balance/rules/combat.tres`); structure melee via `CombatDamage.resolve_melee_vs_structure`; shop cost `cost * 1.35^level`, refund = last level price; melee / tower / stat tests updated + `test_wp23_balance.py` |
| 2026-11-28 | **CP-30** Heal Tower (WP-24) | **Headless-tested in Godot 4.7.2.** `BuildingDef.Kind.HEAL_TOWER` (appended), `heal_tower_def.tres` / `heal_tower.tscn`; host `_tick_heal` repairs own finished Walls in 220 px radius at 6 HP/s ×1.18/level; `[H]` build slot; selection rows; `heal_tower_test` + `test_wp24_heal_tower.py` |
| 2026-11-28 | **CP-31** Hunter sword swing (WP-11) | **Headless-tested in Godot 4.7.2 (offline swing); multiplayer not tested.** `WeaponPivot` + `Weapon_sword.png` on `hunter.tscn`; Tween arc ≤ `attack_interval`; unreliable `_rpc_play_swing` from `_perform_melee`; cosmetic only; `test_wp11_swing.py` |
| 2026-11-28 | CP-26 / CP-27 / CP-30 follow-up (user feedback) | **Headless-tested in Godot 4.7.2.** `C` no longer centers the camera (`F` only); Upgrade hotkey = build key (`[W] Upgrade` Wall, `[C] Upgrade` Mine), `U` removed; Heal Tower upgrades only via picks `[1] Amount` / `[2] Frequency` (`BuildingDef.HealPath`, pulse model 6 HP / 1.0 s, +20 % per pick, host requires a pick); all sandbox / god-mode chrome in the **left** screen half (first right, then moved left on request) via shared `game/sandbox/sandbox_layout.gd`, top-left anchored (`test_sandbox_left_half.py`) |
| 2026-11-29 | **CP-32** Walk-to-build + unified command queue (WP-25) | **Headless-tested in Godot 4.7.2; remote-client queue sync not tested (bots do not build).** No build range: a placement click is a build site in the unit's single `_command_queue` (with Shift+RMB / Shift+A waypoints); the Runner walks next to the site (`BuildOrder`: REACH 40, STAND_OFF 20, rounded approach ring, BLOCKED_WAIT 3 s) and `ConstructionManager.place_now` builds + spends Crystals on arrival. Shift/Ctrl appends in click order, any plain command replaces the queue; `MoveChainVisual` draws sites as cyan rects from the host-synced queue. `build_order_test` (geometry, pay-on-arrival, queue/replace/cancel, mixed chains, blocked site, real walk); `integration_test.cmd` 35/35 |
| 2026-11-29 | **CP-33** Balance data in `.tres` (`balance/`) | **Headless-tested in Godot 4.7.2; not visually checked.** Every tunable number in one `.tres` per thing, named after it: `balance/buildings|units|skills|shop|progression|rules/`. Per-level `hp_per_level` / `cost_per_level` / `build_seconds_per_level` tables; shop items, Hunter level-up rolls and XP curve moved out of GDScript; Inspector groups per building kind; `balance_data_test` |
| 2026-11-29 | **CP-34** One-command integration test | **Run end to end.** `integration_test.cmd` (no args, Godot path remembered in `godot_path.local`): import, `tools/test/*.py`, every automated test scene, multiplayer smoke test, Web export + serve check; logs kept only for failures; the 5 known-failing tests fixed (all stale) |
| 2026-11-29 | **CP-35** Command chaining rules (WP-25 follow-ups) | **Headless-tested in Godot 4.7.2; not visually checked.** Chained (Shift/Ctrl) commands never interrupt the running action (plain move, attack, attack-move, repair, build walk) — only direct commands do; Shift+RMB on an enemy queues an attack; red Shift+A legs are real attack-moves; dotted path only for chains |
| 2026-11-29 | **CP-36** Hunter level-up popup beside the selection panel | **Headless-tested in Godot 4.7.2; not visually checked.** Selection panel centred on screen; `HunterUpgradePanel` 548×200 (same height) directly right of it; compact 172×146 cards (shop cards unchanged); header 18 / 14 pt |
| 2026-11-29 | **CP-37** Destroy confirm `D`, `D` | **Headless-tested in Godot 4.7.2; not visually checked.** Inline destroy question confirms with `D` (or Enter) instead of `Y`; `N` / Esc cancel; the opening `D` never confirms on its own |
| 2026-11-29 | **CP-38** Item Shop on the minimap | **Headless-tested in Godot 4.7.2; not visually checked.** Neutral yellow marker for every viewer once any part of the shop was seen (`VisionSystem.has_explored_rect`); stays afterwards |
| 2026-11-29 | **CP-39** GDScript warnings cleared | **Headless-tested in Godot 4.7.2; not visually checked.** All 48 load-time warnings fixed without behaviour change (found with `--debug` on a project copy); integration test green |
| 2026-11-29 | **CP-40** Heal Tower: radius ring + focused healing | **Headless-tested in Godot 4.7.2; not visually checked.** Heal radius circle while selected and while placing; one Wall per pulse (nearest damaged first since CP-41); 2 Walls from Lv 10, 3 from Lv 18 (`heal_extra_target_levels`); panels show `220 · N walls` |
| 2026-11-29 | **CP-41** Heal Tower focus (right-click) | **Headless-tested in Godot 4.7.2; not visually checked.** With a Heal Tower selected, RMB an own Wall in range = heal focus (healed first whenever damaged, kept while full); RMB the ground resets; default target is the nearest damaged Wall; host-validated, replicated, dashed line to the focus |
| 2026-11-29 | **CP-42** Heal Tower heals every own structure | **Headless-tested in Godot 4.7.2; not visually checked.** Walls, Towers, Crystal Mines and other Heal Towers (never itself), like Runner repair; RMB focus on any own structure; Runner repair and Heal Tower stack on one target (measured 40 + 12 HP in 2 s) |
| 2026-11-29 | **CP-43** Runner repair in dense wall layouts — reverted | Edge-based repair reach + free stand point was tried and **reverted on request**: repair is centre-based again (reach = `selection_hit_radius` + `cast_range`, straight-line stand point). Known limitation stays: in rows / blocks of Walls some Walls cannot be reached (no pathfinding) |
| 2026-11-30 | **CP-50** Hunter rework: skills per level + item shop (WP-32) | **Headless-tested in Godot 4.7.2; full integration test green; not playtested.** Max level 18, XP 200 × 1.2^(L−1) (0.15 / damage on structures, 1.0 on Runners), fixed growth +22 HP / +1.8 damage / +0.25 regen per level; one skill point per level; skill pool of six (Seek, Sprint, Breaker, Plunder / Frenzy, Phase) with a loadout of 3 basics + 1 ultimate picked during the Runner preparation; level-up popup with 4 skill cards (keys 1–4); skill bar Q/W/E/R with rank pips + cooldown sweep; 6 items × 3 levels + `STRUCTURE_DAMAGE`; farm rate `+X/s` in the resource bar instead of world numbers; regen in its own selection-panel column; sandbox Test panel (level, skills, no cooldowns, instant build). Random level-up cards / rarity / Luck removed. Commit `33e9a1c` |
| 2026-12-01 | **CP-52** Hunter bot uses skills, skill points and the shop (WP-34) | **Headless-tested; smoke run requires the bot to raise a skill over the network.** `HunterBotBrain`: point order (ultimate first), situational casts, shopping trips with timeout; works as a client peer and with any loadout. Merge `c23929c` |
| 2026-12-01 | **CP-53** Readable Hunter skills: world effects + status icons (WP-35) | **Headless-tested + rendered check.** `SkillEffects` on every peer from the replicated skill state: Sprint afterimages, Breaker blade glow, Frenzy aura, Plunder sparkles, Phase shimmer; status-icon row above the Hunter; Seek stays caster-only. Merge `f103f51` |
| 2026-12-01 | **CP-51** Runner curves, plain upgrades, structure bounty, item prices (WP-33, H-22, H-23) | **Headless-tested; `balance_curve_test` (A-1, A-3); full integration test green.** Mine curve "M" (2 … 200 per 2 s tick, Lv 3 costs 65), Wall / Tower / Heal Tower cost ×1.6, Tower +15 % damage and Heal Tower +15 % heal per level, Heal Tower one target; Tower / Heal Tower picks removed, plain `[W]/[T]/[C]/[H] Upgrade`; structure bounty on destruction `round(15 + 0.3 × invested)` (raised from 20 % in `c4fae11`), owner demolish within 10 s still pays, `+N` pop in the resource bar; item prices 100 / 500 / 2500. Merge `ce71782` |
| 2026-12-02 | **CP-45** Research Center + 12 research (WP-27) | **Headless-tested; full integration test green (49 passed); not playtested.** Research Center (key `R`, one per player, 3 levels → 3 tiers), research start / countdown / cancel + 50 % refund (also on destroy), research belongs to the player; Research panel (`E`, tabs Tower / Base / Character); Tower specialization `[1]–[4]` (Focus, Frost, Wound, Warden) with replicated Hunter Frost / Wound status + tint; Wall Shield, Emergency Heal, Shield Restore, Repair Efficiency, Toughness, First Aid, Light Feet, Dodge Roll (`Space`). Merges `3622af1`, `b782337`, `e2c662c` |
| 2026-12-02 | **CP-56 / CP-57** Left HUD docks: Item Shop + Research (WP-40, WP-41) | **Headless-tested + rendered check; full integration test green (50 passed); not playtested.** Item Shop and Research panel are slim left docks (`HudDock`, 360 px, no full-screen dim) with 340×48 `UpgradeRow`s. Shop closes on any world click (RMB still moves the unit, LMB still selects), RMB on the dock, Esc, ×, or walking out of reach. Research dock follows the selection: opens on the own center, closes on any other selection. One dock at a time; right of the sandbox column while it is visible. `tests/hud/hud_dock_test` |
| 2026-12-02 | **CP-58** Rebalance ×10 + flatter curves; Tower spec as a stat | **Headless-tested; full integration test green (50 passed); not playtested.** All Crystal numbers ×10 (start 200, items 1000 / 5000 / 25000, research and Research Center ×10, bounty base 150); Hunter 1.0 Crystals per damage (×2 on top); Crystal Mine 20 … 540 per tick (270 / s), payback 70 → 400 s, maxed after ~18 min with 30 % of the income elsewhere (≥ 12 min all-in); Wall / Tower / Heal Tower cost ×1.35, max Lv 12, Wall HP ×1.25, Tower damage / Heal ×1.2 per level. Tower specialization shows its researched value as a stat (`Frost -20 % speed`, tooltip with level / duration / next level) in the selection and building panel. `balance_curve_test` E-1 / E-2 |
| 2026-12-02 | **CP-54** Volcano map as the default arena (WP-38) | **Headless-tested + rendered checks; not playtested.** `game/maps/volcano_map/` (6144×4096 at `PlateauMap.MAP_ORIGIN`, one bounds definition for unit clamp / camera / minimap / grid / vision); obstacles on the `obstacle` layer; generated cliff bands, ramp rails, gate posts and gate lines (`tools/volcano_map_terrain.py`); Runner body radius 14 / Hunter 28 (+12 melee range), sprite scaled along; spawns and shop from map markers; minimap shows the map; old `arena_plateau` and its tile tools removed. `tests/maps/volcano_map_test` (flood fill: open / closed gates / door) |
| 2026-12-02 | **CP-59** Rescale (smaller map, bigger figures, 2-Wall gates) + wheel zoom | **Headless-tested + rendered checks; full integration test green; not playtested.** Map 3840×2560 (art ×2.5), build cells 64 px, Runner r 22 / Hunter r 40 (melee 100); rims generated too, Ramp 4 re-traced; gates of 2 Walls with a geometrically checked door cell (`gate_door`) or end gap, posts dropped; mouse wheel zoom 0.5–1.5 towards the cursor. `volcano_map_test`, `camera_zoom_test` |
| 2026-12-02 | **CP-60** Build raster + footprint plates | **Headless-tested + rendered check; full integration test green (53 passed).** While placing, the cells around the cursor show green (buildable) / darkened + red-hatched (blocked) from the real placement rules; every structure with art stands on a dark plate with outline the size of its collider, so narrow Tower / Mine art no longer suggests walkable gaps. `tests/construction/build_grid_overlay_test` |
| 2026-12-02 | **CP-55** Hunter recovery: regen ×2 + shop sanctuary ×10 (WP-39) | **Headless-tested; not playtested.** Hunter regen 6 HP/s +0.5 per level (was 3 / +0.25); within 300 px of the Item Shop ×10 (`RoleConfig.sanctuary_regen_multiplier`, Hunter only) once out of combat (3 s after the last hit); no building in that circle; faint ground ring. `item_shop_test` (`_test_sanctuary_regen`, `_test_sanctuary_blocks_building`), `stat_calculation_test` |
| 2026-12-02 | **CP-62** Seek reveals a clicked area (WP-43) | **Headless-tested + rendered check; not playtested.** `Q` arms Seek (dashed ring at the cursor), LMB on the world or minimap casts it there, RMB / Esc / `Q` cancel; the host reveals a 250 … 350 px area for 6 … 10 s to the caster only, as a temporary vision source that ignores cliffs; minimap ring; Runner arrows removed; the bot scouts the plateaus in turn. `seek_targeting_test`, `hunter_skills_test`, `vision_test` |
| 2026-12-02 | **CP-61** Fog stops at cliffs, click markers above the fog, smaller minimap frame | **Headless-tested; not playtested.** Vision only reveals the source's own terrain level (lowland or one plateau; ramps belong to both), also for enemy-unit visibility; move / attack / repair click markers and the move chain draw above the fog; the minimap camera frame is 60 % of the real view, centred on the camera. `vision_test` (`_test_vision_stops_at_cliffs`, `_test_minimap_camera_frame`), `volcano_map_test`, `move_click_marker_test` |

Older CP-01 … CP-07 rows without a date above were already present before this tracking file existed; the 2026-11-19 audit only recorded their status, not their original land date.

**Known pre-existing test failures (fail identically on HEAD `777f192`, not caused by CP-25 … CP-31):** `lobby_and_selection_test` (5: runner spawn elevated base ×4, Runner team listing), `repair_skill_test` (unlocked shield shows its bar), `vision_test` (3 fog checks), `tools/test/test_cp23_seek_build.py` (regen 2.0 vs config 3.0), `tools/test/test_cleanup_dry.py` (`tests/multiplayer` still present).

**Resolved 2026-11-29:** all of the above were stale tests, not game bugs, and were updated: spawn gizmos moved to the real 220 px spawn ring + `(you)` label in `lobby_and_selection_test`; full shield hides its bar (same rule as HP) in `repair_skill_test`; far points kept inside the 40x28 map in `vision_test`; regen 3.0 / 3.0 in `test_cp23`; stale `tests/multiplayer/` removed. `integration_test.cmd` runs everything.

---

## CP-01 — Project and session skeleton

| Item | Status | Evidence |
| --- | --- | --- |
| Runnable Godot 4.7 project | Done | `project.godot` |
| Autoload stack | Done | `LaunchOptions`, `NetworkManager`, `GameManager`, `SceneTransitionManager`, `SettingsManager`, `SoundManager`, `BotClient`, `Sandbox` |
| Scene transitions only via manager (`from` → `to`) | Done | `autoloads/scene_transition_manager.gd` |
| Direct scene open for isolated tests | Done | `--scene=lobby\|selection\|game`, empty `from` supported |
| Lobby (s0) host / join / roster / continue (ENet UI) | Done | `ui/lobby/` — Host/Join local; ENet-only |
| Role selection (s1) left Runners / right Hunter | Done | `ui/role_selection/` |
| Exactly one Hunter; random among Hunter requests; random if none | Done | `GameManager.choose_hunter_id` |
| Game (s2) match scene | Done | `game/match/` |
| Each session screen testable alone | Done | Launch options + sandbox open buttons + session tests |

**Doc owners:** `gameplay.README.md` §2, `project_architecture.README.md` §6.2–6.3, `instructions.README.md` §2 / §7

---

## CP-02 — Multiplayer networking

| Item | Status | Evidence |
| --- | --- | --- |
| ENet host / join on localhost | Done | `autoloads/network_manager.gd` |
| Host-authoritative roster and RPCs | Done | `autoloads/game_manager.gd` |
| Clients send intent, host applies | Done | Movement orders, side votes, skip prep |
| Peer disconnect handling → lobby | Done | `_on_peer_left`, `_on_disconnected` |
| Steam / GodotSteam | Removed | Addon deleted; `NetworkManager` has no Steam APIs |
| Public matchmaking / lobby browser | Not in scope yet | Explicit exclusion in architecture §7.4 |

**Doc owners:** `project_architecture.README.md` §7, `instructions.README.md` §2

---

## CP-03 — Match lifecycle

| Item | Status | Evidence |
| --- | --- | --- |
| Phases: Lobby → Role Selection → Runner Preparation → Hunter Active | Done | `GameManager.Phase` |
| Configurable head start (default 60s) | Done | `balance/rules/match.tres`, CLI `--head-start` |
| Preparation timer + host skip | Done | `_process`, `request_skip_preparation` |
| Wait until all peers report scene ready | Done | `report_scene_ready`, `all_players_loaded` |
| Runners spawn in preparation | Done | `game/match/match.gd` |
| Hunter spawns only after preparation ends | Done | `_spawn_pending` + `HUNTER_ACTIVE` |
| All players spawn on a ring around map center (no stacking) | Done | `PlateauMap.spawn_ring_positions` + `Match.spawn_ring_radius` (default 160) |
| Role-specific selectable Runner / Hunter sprites | Done | `ui/role_selection/`, `src/units/unit/unit.gd`, `GameManager` sprite index; default textures in `hunter.tscn` / `runner.tscn` (runtime still overrides by `sprite_index`; no RoleConfig tint on sprites) |
| Shared health bar on each Runner / Hunter | Done | `src/units/unit/unit.tscn`, `ui/hud/health_bar/` |
| Lava map background (`arena_plateau` / tiles v3) | Done | `game/maps/arena_plateau.tscn`, `game/match/match.tscn` (not space atlas); editor spawn preview + optional props layer |
| Minimal match HUD (phase, timer, local role / HP / observer) | Done | `game/match/hud.tscn` + `hud.gd` (layout in scene; status top-center under sandbox action bar) |
| Reset match to lobby | Done | `GameManager.reset_match` |
| Match / network logging | Done | `src/logging/game_log.gd` |
| Match finished / win-loss (`Phase.ENDED`) | Done | `GameManager._finish_match` when all Runners or Hunter are down |
| Player `alive` / elimination → observer | Done | `eliminate_player`; dead local player keeps free camera |

**Doc owners:** `gameplay.README.md` §3–§6, `project_architecture.README.md` §6.4

---

## CP-04 — Units, movement, navigation

| Item | Status | Evidence |
| --- | --- | --- |
| Shared `Unit` CharacterBody2D scene inherited by Runner / Hunter | Done | `src/units/unit/unit.tscn`, `src/units/unit/unit.gd` |
| Right-click move intent → host path order | Done | `_unhandled_input`, `_submit_move_order` |
| Host simulates movement; clients interpolate | Done | `unit.gd` + `src/navigation/movement.gd` |
| Units and requested move destinations stay inside map bounds | Done | `Unit._clamp_to_map`; bounds match the lava background |
| Circular collision shape smaller than the selected sprite | Done | `src/units/unit/unit.tscn` |
| Path follow + replace current order | Done | `path_follow.gd`, `movement.order_move` |
| Movement speed driven by stats | Done | `StatSheet` → `UnitMovement.speed` |
| Free match camera with edge scroll + `C` center, map-aware bounds, configurable zoom (default 1.0) | Done | `game/camera/match_camera.gd`, `game/match/match.tscn` |
| Edge-scroll speed + trigger zone exports | Done | `camera_speed` default `1600`; `edge_margin` default `48` (nearer screen edge) |
| Middle-mouse camera drag pan | Done | Hold MMB to drag; release to stop; pauses edge-scroll while dragging |
| Camera overscroll padding (`bound_padding`, default 360 screen px, zoom-aware) | Done | Map corners stay inset; units at map edge remain readable — see `controls.README.md` §2.2 |
| No edge scroll while cursor is over blocking UI | Done | `gui_get_hovered_control()` gate — settings dock, minimap, sandbox chrome |
| No auto-recenter on eliminations / roster updates | Done | Free camera stays put; snap only on `_ready`, `C`, or minimap LMB |
| Minimap LMB recenters camera on clicked world position | Done | `MatchMinimap` + `MatchCamera.center_on` |
| Minimap RMB / Shift+RMB / A+LMB / Shift+A+LMB commands | Done | Move, green chain, attack-move, red attack-chain via `minimap_to_world` |
| Right-click move marker (pop + fade; blue move / red attack) | Done | `src/fx/move_click_marker.gd` (local only) |
| Shift-click move / attack-move chain (green + red, mixable) | Done | `MoveChainVisual`; chain path outranks in-range auto-attack |
| Move-marker automated tests | Done | `tests/fx/move_click_marker_test.gd` |
| Straight-line movement | Done | `NavigationPaths.to_point` returns the destination as a single waypoint |
| Move-command automated tests | Done | `tests/navigation/move_command_test.gd` |

**Doc owners:** `controls.README.md` §1.2 / §1.3 / §2 camera subset, `minimap.README.md` §2.3, `project_architecture.README.md` § navigation

---

## CP-05 — Stats calculation

| Item | Status | Evidence |
| --- | --- | --- |
| Supported stats per `stats.README.md` | Done | `src/stats/stat_block.gd` |
| Flat + percentage modifiers; `ALL_DAMAGE` scope | Done | `src/stats/stat_modifier.gd` |
| Final value formula + chance / non-neg constraints | Done | `src/stats/stat_sheet.gd` |
| Role base stats as resources | Done | `hunter_config.tres`, `runner_config.tres` |
| Automated calculation tests (incl. docs example) | Done | `tests/stats/stat_calculation_test.gd` |
| Runtime health from `max_health` | Done | `HealthComponent` + unit sync |
| Hunter melee damage / Runner damage `0` | Done | Role configs + `CombatDamage` |
| Crit / lifesteal / defense / regen consumed in melee | Partial | Wired in `CombatDamage` / regen tick; defaults currently 0 for clear fights |

**Doc owners:** `stats.README.md` §1–§2

---

## CP-08 — Basic melee combat

| Item | Status | Evidence |
| --- | --- | --- |
| Health component | Done | `src/components/health/health_component.gd` |
| Host melee swing + acquisition / attack range | Done | `src/combat/attack_controller.gd`, `unit.gd` |
| Right-click attack command with chase + red target flash | Done | Unit input + `_submit_attack_target` + `MoveClickMarker` / selection flash |
| A+LMB attack-move (red ground marker) | Done | `SelectionManager.attack_move_armed` + `issue_attack_move` |
| Plain RMB cancels attack / chain (move priority) | Done | Clears explicit target + chain; auto-attack does not interrupt active player move |
| Shift-click chains outrank in-range auto-attack | Done | Active `_move_chain` skips combat acquire until waypoints finish |
| Hunter bot chases / attacks nearest Runner | Done | `_hunter_bot_chase` |
| Elimination + observer + match end | Done | `GameManager.eliminate_player`, HUD observing text |
| Melee damage automated tests | Done | `tests/combat/melee_damage_test.gd` |

**Still open:** hitbox/hurtbox scenes, ranged/magic projectiles — see WP-01.

---

## CP-09 — Entity selection

| Item | Status | Evidence |
| --- | --- | --- |
| `src/selection/` manager + resolver + circle + drag box | Done | `selection_manager.gd`, `selection_resolver.gd`, `selection_circle.gd`, `drag_select_box.gd` |
| Left-click select / clear on empty ground | Done | `SelectionManager` point selection |
| Hold-drag transparent selection rectangle | Done | `DragSelectBox` + drag threshold |
| Hover thin circle → selected thick circle | Done | `SelectionCircle` hover/selected widths |
| Colors: own green / runner-team blue / hunter red | Done | `SelectionCircle` + `Unit._selection_circle_color` |
| Selectable vs controllable (own group only) | Done | Right-click gated by `SelectionManager.is_controllable_selected` |
| Priority: own → player figures → NPC; else random | Done | `SelectionResolver` + `tests/selection/selection_priority_test.gd` |
| Spec in controls doc §1.1 | Done | `docs/controls.README.md` |
| Selection Panel HUD | Moved to CP-10 | Minimal portrait + stats strip |

**Doc owners:** `controls.README.md` §1.1 / §3.1, `project_architecture.README.md` § `src/selection/`

---

## CP-10 — Selection panel and minimap HUD

| Item | Status | Evidence |
| --- | --- | --- |
| Fixed-size bottom selection strip | Done | Panel size grown with UI polish (`580×168` in `SelectionPanel.PANEL_SIZE`); empty vs selected does not resize |
| Portrait always present | Done | Empty chrome when nothing selected; sprite / building icon when selected |
| Portrait chrome = grey XP double ring (supersedes affinity-colored StyleBox ring) | Done | See **CP-19** (`PortraitXpRing`); legacy `selection_ring_style.tres` / `%Ring` kept hidden |
| Combat stats grid (2×3) with clean icons | Done | Damage / crit / defense / lifesteal / attack speed / move; `StatIcons` + `assets/sprites/stats/clean/` |
| Stats column spaced right of portrait | Done | Body `HBoxContainer` separation `28` (`selection_panel.tscn`) |
| Stat values as colored final | Done | White at base, green above, red below (`StatIcons.format_value`) |
| Health bar under stats + regen `+X` when not full | Done | Fill = current / max; regen label for units only; **no level caption** beside the bar (level is on the portrait badge — CP-19) |
| Building kind rows in the same strip | Done | Tower / Wall / Mine rows via `_show_building` (CP-17); structure level on badge |
| `C` always centers on local own unit (ignores foreign selection) | Superseded (CP-26) | `F` now centers / follows (`game/camera/match_camera.gd`); `C` is Crystal Mine only |
| Bottom-left minimap with current map asset | Done | `ui/hud/minimap/minimap.tscn` + frame StyleBox `.tres` |
| Unit pixels at relative world positions | Done | Mapped via `Unit.MAP_BOUNDS` |
| Viewer-relative pixel colors (own green; enemies red; allied runners blue) | Done | `Unit.minimap_marker_color` — Hunter sees Runners as red |
| Camera frustum outline + equal-size own/other dots | Done | `minimap_dots.gd` |
| Spec updates | Done | `minimap.README.md` §2.1–2.3, `selection_panel.README.md` §2 |

**Still open:** fog-of-war filtering on minimap, context-action buttons, cursors — see WP-04 / WP-05.

**Doc owners:** `selection_panel.README.md`, `minimap.README.md`, `controls.README.md` §1.4 / §2

---

## CP-13 — Editor-previewable UI / unit scenes

| Item | Status | Evidence |
| --- | --- | --- |
| Match HUD as scene (status + minimap + selection panel instances) | Done | `game/match/hud.tscn`; `match.tscn` instances it |
| Selection panel / minimap StyleBox resources | Done | `ui/hud/selection_panel/*_style.tres`, `ui/hud/minimap/minimap_frame_style.tres` |
| Shared menu StyleBoxes | Done | `ui/styles/` (card, buttons, line edit, item list, side panels) |
| Lobby / role selection shell layouts in `.tscn` | Done | Dynamic rows / actions still code-filled |
| Unit default sprites for editor preview | Done | `unit.tscn` / `hunter.tscn` / `runner.tscn` |
| UI kit gallery for Margin/Scroll + widgets | Done | `ui/widgets/ui_kit/ui_kit.tscn` |
| Runtime truth stays in scripts / resources | Done | Scenes own layout + visual defaults only — see `project_architecture.README.md` §5.3 |

**Doc owners:** `project_architecture.README.md` §5.3, `ui_audio.README.md`, `selection_panel.README.md`, `minimap.README.md`

---

## CP-11 — Grid building foundation

| Item | Status | Evidence |
| --- | --- | --- |
| Building README (grid, footprint=hitbox, layers) | Done | `docs/building.README.md` |
| Construction doc points at grid placement | Done | `docs/construction.README.md` §2 |
| Physics layers world/obstacle/unit/building/destructible/item | Done | `project.godot` + `src/construction/physics_layers.gd` |
| Build grid + placement validator | Done | `build_grid.gd`, `placement_validator.gd` |
| Building footprint spawns matching rect hitbox | Done | `src/buildings/building.gd` / `building.tscn` |
| Interactive grid placement test scene | Done | `tests/construction/building_grid_playground.tscn` |
| Headless footprint / blocker-mask tests | Done | `tests/construction/build_grid_logic_test.gd` |

**Still open:** see CP-15 below for what landed; navigation still does not route around structures (straight-line paths — CP-04 §"Still open").

**Doc owners:** `building.README.md`, `construction.README.md`

---

## CP-15 — Match-integrated construction and Crystal economy

| Item | Status | Evidence |
| --- | --- | --- |
| Runner-only build UI, bottom-right (mirrors the minimap corner) | Done | `ui/hud/building_panel/` |
| Clickable per-structure images to pick what to build | Done | `src/buildings/building_icons.gd` (generated at runtime, no art dependency) |
| Grid ghost preview + collision validation while placing | Done | Reuses `BuildGrid` / `PlacementValidator` / `BuildGhost` from CP-11 |
| Host-authoritative build / upgrade / destroy requests | Done | `src/construction/construction_manager.gd`, `BuildingSpawner` |
| Runner can destroy their own structures from the build UI | Done | `BuildingPanel` Destroy button → `ConstructionManager.request_destroy` |
| Crystal cost to build; default balance 1,000,000 / player | Done | `src/economy/economy_config.gd` + `GameManager.crystals_for/try_spend_crystals/grant_crystals`, reset each `RUNNER_PREPARATION` |
| Construction is not instant; replicated progress bar | Done | `Building.state` (`UNDER_CONSTRUCTION` / `UPGRADING` / `IDLE`) + `BuildProgressBar` |
| Wall / Tower / Crystal Mine structures, each with an object scene | Done | `src/buildings/wall.tscn`, `tower.tscn`, `crystal_mine.tscn` (one shared `building.gd`, data-driven by `BuildingDef`) |
| Structures have HP and are attackable by the Hunter | Done | `HealthComponent` on `Building`; `Unit._enemy_candidates()` includes `"buildings"` group for the Hunter; `Unit._perform_melee_on_building` |
| Walls (and other structures) physically block unit movement | Done | `Unit` collision mask now includes the `building` layer (`src/units/unit/unit.tscn`) |
| Level system: cost, HP, and build time all increase per level | Done | `BuildingDef.cost_for_level/hp_for_level/build_seconds_for_level` (exponential growth, configurable per type) |
| Crystal Mine generation (`2^(level-1)` crystals / tick) | Done | `BuildingDef.mine_output_for_level`, matches docs/economy.README.md §2.1 table through level 12 |
| Tower acquires and auto-attacks Hunters in range | Done | `Building._tick_tower` (reuses `AttackController`) |
| Headless logic test (levels, costs, economy spend/grant) | Done | `tests/construction/building_economy_test.gd` + `scripts/test/building_economy_test.ps1` |
| Interactive test scene (build UI + grid, no lobby required) | Done | `tests/construction/building_system_playground.tscn` |

**Deliberately out of scope (not requested):** Hunter Crystal income from damage dealt (`docs/economy.README.md` §3.1 — WP-03); Hunter Shop; explicit right-click targeting of a building (the Hunter still auto-engages a nearby building via normal combat acquisition); real pathfinding around structures (existing straight-line movement limitation, now more visible once Walls exist).

**Doc owners:** `building.README.md`, `construction.README.md`, `economy.README.md`

The balance rows above (1,000,000 Crystals, `2^(level-1)`) and the "out of scope" Hunter damage income are superseded by CP-16.

---

## CP-16 — Crystal rebalance, Tower projectiles, Wall shield, Runner repair

**Verification:** every item was implemented and checked by code review plus an independent reviewer pass; nothing has run in Godot yet ("Done" here means written and reviewed). A–C landed in `b674c55`, D and the E docs in the following commit. The editor pass is WP-16 E in `working_packages.README.md`.

| Item | Status | Evidence |
| --- | --- | --- |
| Starting Crystals 20; Hunter 0.2 Crystals / applied damage | Done | `balance/rules/economy.tres`; `GameManager.award_damage_crystals` called from both melee sites in `unit.gd` |
| Costs ×1.8 per level, max levels Mine 11 / Wall 20 / Tower 20, mine 2 → 2048 | Done | `src/buildings/defs/*.tres`, `BuildingDef` |
| Coalesced 4 Hz roster broadcast for income | Done | `GameManager._mark_players_dirty` / `PLAYERS_SYNC_INTERVAL` |
| Crystal HUD top-center for both roles with mine income `+X/s` | Done | `ui/hud/resource_bar/` |
| Build panel restructure (detail line, Max level, tower pick grid) | Done | `ui/hud/building_panel/` |
| Tower stats on `StatSheet`, `ATTACK_RANGE` appended | Done | `Building._setup_tower_stats` / `_rebuild_tower_stats`, `StatBlock.Stat.ATTACK_RANGE` |
| Homing projectile; damage on impact; cosmetic client copy | Done | `src/combat/projectile.{gd,tscn}`, `Building._broadcast_projectile` |
| One of four tower stat picks per upgrade, host-validated, applied on completion | Done | `ConstructionManager._server_upgrade`, `Building.queue_tower_pick` |
| Wall shield from Lv 15 (soak first, delayed recharge), replicated + shield bar | Done | `src/components/shield/shield_component.gd`, `Building.apply_damage`, `building.tscn` |
| Runner `repair` skill: RMB own damaged structure, host-validated | Done | `src/skills/` (`SkillDef`, `repair_def.tres`, `RepairSkill`), `Unit.server_repair_tick` |
| Headless tests | Done (not run) | `tests/combat/tower_projectile_test`, `tests/skills/repair_skill_test`, `tests/construction/building_economy_test` + `scripts/test/*.ps1` |
| Interactive harnesses | Done (not run) | `tests/construction/tower_combat_playground.tscn`, `wall_repair_playground.tscn`, `building_system_playground.tscn` |
| Match integration pass in the editor | Not done | WP-16 E — needs Godot (`godot --headless --import` first) |

**Open balance decisions:** listed under WP-16 "Open decisions for the user" (late-level costs, repair numbers, shield-damage income, crit cap, panel margins).

**Doc owners:** `economy.README.md`, `construction.README.md`, `controls.README.md`, `stats.README.md`, `building.README.md`

---

## CP-17 — HUD overhaul: HudMode, building selection, Runner A-destroy

**Verification:** implemented and checked by code review; nothing has run in Godot yet ("Done" here means written and reviewed), same as CP-16. The editor pass is WP-17 E in `working_packages.README.md`.

| Item | Status | Evidence |
| --- | --- | --- |
| Match HUD corners unchanged (minimap BL, SelectionPanel BC, BuildingPanel BR) | Done | `game/match/hud.tscn` |
| Building panel ~300×360 | Done | `ui/hud/building_panel/building_panel.tscn` (`custom_minimum_size`) |
| `HudMode` UNIT_BUILD / BUILDING_MANAGE mutual exclusion | Done | `src/hud/hud_mode.gd`; `ui/hud/building_panel/building_panel.gd` |
| `BuildingPanel.is_armed` + `"building_ui"` group preserved | Done | `building_panel.gd`; callers in `unit.gd` / `selection_manager.gd` |
| Building selection circle + hover/selected visuals | Done | `src/buildings/building.gd` (`set_selection_hover` / refresh); `SelectionCircle` on building scene |
| Owned buildings resolve as OWN tier | Done | `src/selection/selection_resolver.gd` (`is_own`) |
| SelectionPanel building portrait / kind stats / HP | Done | `ui/hud/selection_panel/selection_panel.gd` (`_show_building`); structure **level on portrait badge** (CP-19), not beside HP |
| Upgrade / Destroy / tower picks only in BUILDING_MANAGE | Done | `building_panel.gd` + `HudMode.can_manage_building` |
| Destroy → `request_destroy`; `_server_destroy` runs `_can_build` | Done | `src/construction/construction_manager.gd` |
| Destroy clears selection + auto-selects local unit | Done | `Building._exit_tree` → `SelectionManager.notify_entity_removed` |
| Runner A arms with melee 0; A+LMB own building → destroy | Done | `HudMode.can_runner_a_destroy`; `selection_manager.gd` |
| Hunter A-move combat unchanged; Hunter RMB attacks buildings | Done | `unit.gd` `_request_attack_building` |
| Shared `stat_icon_row` + recycled StatIcons / crystal icon | Done | `ui/hud/widgets/stat_icon_row.tscn`; `StatIcons`; `BuildingIcons.crystal_icon` |
| Offline Python / gdparse verification (no Godot) | Done | `tools/test/test_hud_wp17.py` + `hud_mode_rules.py`; helper `tests/hud/hud_layout_preview.tscn` |
| Match / editor verification | Not done | WP-17 E — needs Godot |

**Doc owners:** `controls.README.md`, `selection_panel.README.md`, `construction.README.md`, `ui_audio.README.md`, `project_architecture.README.md`

---

## CP-18 — Hunter structure attack polish + floating numbers

**Verification:** implemented and checked by code review; nothing has run in Godot yet ("Done" here means written and reviewed), same as CP-16 / CP-17. The editor pass is WP-18 D in `working_packages.README.md`. Floating-number checklist detail: WP-09.

| Item | Status | Evidence |
| --- | --- | --- |
| Footprint-aware melee reach / in-range / approach vs buildings | Done | `src/combat/structure_melee.gd` (`StructureMelee`) |
| Attack range checks use StructureMelee for Building targets | Done | `src/combat/attack_controller.gd` (`in_attack_range`) |
| Building click hit floor 56 px; chase / server attack use approach point | Done | `src/units/unit/unit.gd` (`_clickable_enemy_building_at`, chase, `_server_attack_building`) |
| Stuck move clears when already in melee range of acquired building | Done | `unit.gd` stuck-move handling vs acquired target |
| Hunter bot considers buildings as targets | Done | `unit.gd` `_nearest_hunter_target` |
| Red attack flash on structures | Done | `Building.flash_attack_target_circle` |
| Floating combat / regen numbers (white / yellow / green; rise + fade) | Done | `src/fx/floating_number.gd` (`FloatingNumber.spawn` / `spawn_on`; Kind DAMAGE / CRIT / LIFESTEAL / REGEN) |
| Wired from melee (unit + building), lifesteal, regen (≥ 1 batch), tower projectile hit | Done | Call sites in `unit.gd` / combat / building / regen paths |
| Spec updates | Done | `controls.README.md`; WP-09 Done + WP-18 in `working_packages.README.md` |
| Match / editor verification | Not done | WP-18 D — needs Godot |

**Doc owners:** `controls.README.md`, `construction.README.md`, `ui_audio.README.md`, `working_packages.README.md` (WP-09 / WP-18)

---

## CP-19 — Hunter XP and portrait XP ring

**Owning WP:** WP-14. **Verification:** code-reviewed only; nothing has run in Godot yet. Level-up **stat rewards** remain open (WP-14 still-open).

### Progression

| Item | Status | Evidence |
| --- | --- | --- |
| Shared XP curve + fill helper | Done | `src/progression/xp_progress.gd` — `XpProgress.xp_to_next` / `fill_ratio` / `apply_gain` |
| Curve formula | Done | `xp_to_next(level) = 100 * 1.35^(level - 1)` (`BASE_XP`, `GROWTH`); each level costs more |
| Host-owned `level` + `xp` on units | Done | `Unit.level` (default 1), `Unit.xp` (default 0) |
| Replicated to clients | Done | `unit.tscn` MultiplayerSynchronizer paths `.:level`, `.:xp` (on-change) |
| Hunter gains XP from applied melee damage | Done | `Unit.grant_xp(applied)` after crystals on `_perform_melee_on_unit` and `_perform_melee_on_building` (1 XP per damage point) |
| Overflow level-ups | Done | `XpProgress.apply_gain` carries remainder into the next level(s); logs `XP` on level-up |
| Level-up stat rewards | Done | CP-21 — `HunterUpgradeProgression` + `HunterUpgradePanel` |
| Runners do not earn XP | Done | `grant_xp` no-ops unless role is Hunter; `xp_fill_ratio()` always `1.0` for Runners |

### Selection-panel chrome

| Item | Status | Evidence |
| --- | --- | --- |
| Matching-thickness grey outer + inner rings | Done | `PortraitXpRing.RING_W` (same stroke for both) |
| Dark band between rings | Done | `PortraitXpRing.BAND` / `BAND_W` annulus under the grey strokes |
| Violet XP fill counterclockwise from 12 o'clock | Done | `draw_arc` from `-PI/2` sweeping `progress * TAU` |
| Portrait inset inside the frame | Done | Portrait offsets `14` px; wrap `96×96` |
| Overlapping level badge on portrait | Done | `SelectionPanel` creates `LevelBadge` + `LevelLabel` (bottom-right overlap) |
| Hunter: fill = XP toward next level; badge = `unit.level` | Done | `_show_unit` → `_set_xp_chrome(unit.xp_fill_ratio(), unit.level, …)` |
| Runner: Lv 1 badge + full violet band | Done | `_set_xp_chrome(…, runner_full=true)` → progress `1.0`, violet badge fill |
| Building: structure level on badge; XP band empty | Done | `_show_building` → fill `0`, badge `building.level` |
| Empty selection: grey frame only | Done | `_show_empty` — no fill, badge hidden |
| Legacy affinity-colored `%Ring` Panel | Superseded | Hidden; StyleBox kept for editor compat |
| Stats column moved right of portrait | Done | Body separation `12` → `28` |
| No level text beside the health bar | Done | `_bind_building_health` clears `_regen_label`; units still show `+regen` only |

### Sandbox / docs / tests

| Item | Status | Evidence |
| --- | --- | --- |
| Sandbox **XP +50** (Hunter only) | Replaced (WP-32) | Test panel sets the Hunter level directly (− / + / Lv 1 / Max, `Unit.debug_set_level`); readout shows `Lv / XP / need` and the skill ranks |
| Spec updates | Done | `docs/selection_panel.README.md`, `docs/stats.README.md` §1.3.1, `docs/project_architecture.README.md` (`src/progression/`), WP-14 Done checklist in `working_packages.README.md` |
| Offline Python checks | Done | `tools/test/test_wp14_xp.py` (curve helper, unit grant sites, ring CCW, badge bind, sandbox button, docs) |
| Match / editor verification | Not done | Needs Godot playtest |

**Doc owners:** `selection_panel.README.md`, `stats.README.md`, `project_architecture.README.md`, `working_packages.README.md` (WP-14)

---

## CP-20 — HUD / combat presentation polish

**Verification:** code-reviewed only; nothing has run in Godot yet. Landed alongside / just before CP-19.

| Item | Status | Evidence |
| --- | --- | --- |
| Sandbox Stats panel (active unit) | Done | `game/sandbox/sandbox_panel.gd` — Crit / Crit dmg / Lifesteal / LS amount / Damage / Regen / Reset + XP+50 (CP-19) |
| Plain RMB move outranks auto-attack (cancel polish) | Done | `unit.gd` — do not clear move when already in melee range; move priority over acquire |
| Shift-chain building placement | Done | Construction / building panel keeps placement armed across Shift-placed builds |
| Larger health bars / selection + build UI | Done | `HealthBar` sizes; `SelectionPanel.PANEL_SIZE`; BuildingPanel dimensions |
| World HP bars: structures hide when full; players always show | Done | `HealthBar.show_when_full`; units `true`, buildings / shields `false` |
| Blue crystal-income floating numbers | Done | `FloatingNumber.Kind.CRYSTAL`; mine payout spawn in `building.gd` |
| Colored final stat values in selection strip | Done | Already CP-10 / `StatIcons.format_value` (green / red / white) |

**Doc owners:** `selection_panel.README.md`, `controls.README.md`, `ui_audio.README.md` (HUD sizing notes), `gameplay` / floating-number notes under WP-09 / CP-18

---

## CP-23 — Hunter Seek + Runner build hotkeys / multi-select

**Verification:** code-reviewed only; nothing has run in Godot. Offline Python: `tools/test/test_cp23_seek_build.py`.

| Item | Status | Evidence |
| --- | --- | --- |
| Seek SkillDef (SELF, cooldown 30, duration 10) | Done | `src/skills/skill_def.gd`, `balance/skills/seek.tres`, `src/skills/seek_skill.gd` |
| Host cast + target push; local SeekPresentation | Done | `Unit.request_seek` / `_server_cast_seek` / `_rpc_seek_*`; `src/skills/seek_presentation.gd` |
| Minimap direction arrows during Seek | Done | `ui/hud/minimap/minimap_dots.gd` `_draw_seek_arrows` |
| Seek UI button + `Q` hotkey | Done | Since WP-32 slot Q of `ui/hud/hunter_skill_bar.*`; wired in `game/match/hud.tscn` |
| Build hotkeys W / T / C; Destroy `D` | Done | `ui/hud/building_panel/building_panel.gd` |
| Context-sensitive `C` (mine vs camera) | Done | `match_camera.gd` `_runner_build_mode_active` |
| Double-click select all own buildings of kind | Done | `SelectionManager.selected_group` / `_own_buildings_of_kind` |
| Mass upgrade / destroy for group | Done | BuildingPanel `_managed_buildings` |
| One Crystal Mine per player | Done | `ConstructionManager.owns_crystal_mine` + UI disable |
| Hunter damage → crystals verified | Done | Already CP-16; WP-03 checkbox closed |
| Spec updates | Done | `controls.README.md`, `construction.README.md`, `minimap.README.md`, WP-03 |
| Offline Python checks | Done | `tools/test/test_cp23_seek_build.py` |
| Match / editor verification | Not done | Needs Godot playtest |

**Doc owners:** `controls.README.md` §1.4–§1.6, `construction.README.md` §2–§3, `minimap.README.md` §2.2.1, `economy.README.md` §3.1

---

## CP-24 — Map Scale, HP Bars, Crystal Icon + Central Item Shop

**Verification:** code-reviewed only; nothing has run in Godot. Offline Python: `tools/test/test_cp24_shop_scale.py`.

| Item | Status | Evidence |
| --- | --- | --- |
| Unit HP/name offsets above sprite | Done | `unit.tscn` HealthBar −72/−44, NameLabel −98/−74 |
| Building bars raised with larger footprints | Done | `building.tscn` HealthBar −88/−62 |
| Map 40×28 tiles; `MAP_BOUNDS` sync | Done | `PlateauMap.COLS/ROWS`; `Unit.MAP_BOUNDS` 5120×3584; lava scale 3.333×3.5 |
| Spawn ring 220; hunter off-center | Done | `SPAWN_RING_RADIUS`; `hunter_spawn_position` |
| `CELL_SIZE` 48 | Done | `ConstructionManager.CELL_SIZE` |
| Crystal currency asset icon | Done | `BuildingIcons.crystal_icon` → `crystal_currency_128.png` |
| Central ItemShop entity (3×3, not attackable) | Done | `src/buildings/item_shop/`; spawned from `match.gd` |
| RMB open in range; Leave / Esc / RMB close | Done | `unit.gd` + `ItemShopPanel` |
| Hunter catalog buy → StatModifier + inventory | Done | `ShopCatalog`; `Unit.request_shop_buy` |
| Sell = 100% Crystal refund | Done | `Unit._server_shop_sell` + `grant_crystals` |
| Runner can open; buy list empty | Done | `ShopCatalog.items_for_role` |
| Spec updates | Done | economy / controls / construction / building / stats / WP-03 |
| Offline Python checks | Done | `tools/test/test_cp24_shop_scale.py` |
| Match / editor verification | Not done | Needs Godot playtest |

**Doc owners:** `economy.README.md` §4, `controls.README.md` §1.5.1, `construction.README.md`, `building.README.md`, `stats.README.md`

---

## CP-25 … CP-31 — Feedback batch 2026-11-28

**Verification:** first batch **run in Godot 4.7.2 headless** (full `--import`, then every `scripts/test/*.ps1` scene + new scenes; all new tests PASS). Not yet checked visually in the editor / a real multiplayer match. Owning WPs: WP-19 … WP-24, WP-11 in `working_packages.README.md`.

**Independent review (2026-11-28):** no blockers, no multiplayer-authority bugs. Three issues found and fixed, then re-tested:

- Destroy confirm could open in a **minimized** build panel and invisibly swallow all keys → minimize cancels it, D is a no-op while minimized, `_input` ignores keys while minimized or while a `LineEdit` / `TextEdit` has focus (`building_panel.gd`; new check in `building_panel_wp21_test`).
- **Audio overlay** opened under the sandbox Tests panel / SandboxControls → overlay now lives on its own `CanvasLayer` 110, above the sandbox layer 100 (`settings_menu.gd`).

### CP-25 — Grid pathfinding around structures (WP-19) — reverted

The NavGrid implementation was removed because multiplayer units stopped moving. Movement now uses the straight-line implementation again.

### CP-26 — HUD quick fixes (WP-20)

| Item | Status | Evidence |
| --- | --- | --- |
| Gear dock offsets as constants + `DOCK_RESERVED_RIGHT` (−100) | Done | `ui/widgets/settings_menu/settings_menu.gd` |
| Tests / Stats / SandboxControls clear of the gear (also collapsed); **all god-mode chrome in the left screen half** (column A: action bar + log + Tests; column B: Stats + SandboxControls; clear of HUD status, timer / minimap, lobby card) | Done | `game/sandbox/sandbox_layout.gd`, `sandbox_panel.gd`, `game/match/sandbox_controls.gd`; `tools/test/test_sandbox_left_half.py` (7/7) + headless rect check |
| Audio overlay opens left of the gear, top-aligned, clamped | Done | `SettingsMenu._place_overlay` |
| `F` tap = center, hold = follow; stops on release / text focus / death; `C` no longer centers (Crystal Mine hotkey only, user decision 2026-11-28) | Done | `game/camera/match_camera.gd` |
| Tests + docs | Done | `tools/test/test_wp20_hud.py` (11/11); `ui_audio.README.md`, `controls.README.md` §1.4 / §1.6.1 / §2.1.2, root `README.md` |

**Open:** Stats panel and SandboxControls can still overlap each other (pre-existing, both clear of the gear).

### CP-27 — Build panel rework (WP-21)

| Item | Status | Evidence |
| --- | --- | --- |
| `HotkeyActionButton` (`[Hotkey] Name`, icon, detail, cost row, armed state) | Done | `ui/hud/widgets/hotkey_action_button.{gd,tscn}` |
| Used for Wall / Tower / Mine / Heal Tower / Upgrade / Destroy / Yes / No / 4 picks; 2×2 build grid; no overflow | Done | `ui/hud/building_panel/building_panel.{gd,tscn}`; rect check in headless test |
| Inline "Are you sure?" `[Y] Yes` / `[N] No`; `ConfirmationDialog` removed; A+LMB destroy stays instant | Done | `building_panel.gd` |
| Tower picks 1–4 directly (no `T` arming); Upgrade hotkey = build key (`[W] Upgrade` Wall, `[C] Upgrade` Mine), no `U` | Done | `building_panel.gd` |
| AI art prompts + texture slots with fallback | Done | `assets/sprites/buttons/ai/PROMPTS.md`; exported textures on the widget |
| `is_armed()` + `"building_ui"` contract unchanged | Done | `building_panel.gd` |
| Tests + docs | Done | `tests/hud/building_panel_wp21_test.*`, `tools/test/test_wp21_build_panel.py` (13/13), updated `test_hud_wp17.py` / `test_building_ui_polish.py`; `controls.README.md` §1.6, `construction.README.md` §2 / §6.1 |

**Open:** AI images still to be generated; confirm row swallows all keys (incl. camera) like the old modal dialog.

### CP-28 — Unified stat upgrade card (WP-22)

| Item | Status | Evidence |
| --- | --- | --- |
| `StatUpgradeCard` (icon, name, big `+X`, `(X – Y)`, cost / `Lv N` footer, color-only rarity, Legendary glow) | Done | `ui/hud/widgets/stat_upgrade_card.{gd,tscn}` |
| Shared formatter `StatIcons.format_bonus` / `format_range`; old helpers as wrappers | Done | `src/stats/stat_icons.gd`, `hunter_upgrade_progression.gd`, `shop_catalog.gd` |
| Level-up panel: 3 cards 200×260, no rarity text; RPC flow unchanged | Done | `ui/hud/hunter_upgrade_panel.{gd,tscn}`, `game/match/hud.tscn` (650×340) |
| Shop buy cards with scaled cost + level; sell cards show real refund | Done | `ui/hud/item_shop_panel/item_shop_panel.{gd,tscn}` (820×700) |
| UI kit preview | Done | `ui/widgets/ui_kit/ui_kit.tscn` |
| Tests | Done | `tests/hud/stat_upgrade_card_test.*`, `tools/test/test_wp22_cards.py` (9/9), `test_hud_layout_overlap.py` (4/4) |

### CP-29 — Defense fix + shop price scaling (WP-23)

| Item | Status | Evidence |
| --- | --- | --- |
| Defense `raw * K / (K + max(def, 0))`, never 0; `K` configurable (100) | Done | `src/combat/damage.gd`, `src/combat/combat_config.{gd,tres}` |
| Hunter melee vs structures routed through `CombatDamage` | Done | `resolve_melee_vs_structure` / `roll_lifesteal`; `unit.gd` `_perform_melee_on_building` |
| Defense tooltip shows effective reduction | Done | `ui/hud/selection_panel/selection_panel.gd` |
| Shop `level_of` / `cost_for` (`cost * 1.35^level`) / `refund_for`; host charges scaled cost | Done | `src/shop/shop_catalog.gd`; `unit.gd` `_server_shop_buy` / `_server_shop_sell` |
| Tests + docs | Done | `melee_damage_test` (defense curve), `tower_projectile_test` (+100 def → 6 dmg), `stat_calculation_test` (cost curve, buy/sell neutral), `tools/test/test_wp23_balance.py` (11/11); `stats.README.md` §2.3, `economy.README.md` §4.1 |

### CP-30 — Heal Tower (WP-24)

| Item | Status | Evidence |
| --- | --- | --- |
| `Kind.HEAL_TOWER` appended; pulse model `heal_amount` / `heal_interval` / `heal_radius` + per-pick bonuses; `HealPath { AMOUNT, FREQUENCY }` (append-only) | Done | `src/buildings/building_def.gd` |
| Def + scene (cost 30 ×1.8, HP 300, 220 px, 6 HP every 1.0 s; level-ups raise HP / cost / build time only) | Done | `balance/buildings/heal_tower.tres`, `src/buildings/heal_tower.tscn` |
| Host `_tick_heal` pulses → `Building.repair` on own finished damaged Walls; stacks; REGEN number per pulse | Done | `src/buildings/building.gd` |
| Upgrades only via picks `[1] Amount` (+20 % heal) / `[2] Frequency` (+20 % pulse rate); host rejects upgrade without valid pick; replicated `heal_picks` | Done | `building.gd` (`upgrade_requires_pick` / `queue_upgrade_pick`), `construction_manager.gd` `_server_upgrade`, `building_panel.{gd,tscn}` `HealPickGrid` |
| Construction / icons / build slot `[H]` / selection rows / last-known color | Done | `construction_manager.gd`, `building_icons.gd`, `building_panel.gd`, `selection_panel.gd`, `last_known_building_layer.gd` |
| Tests + docs | Done | `tests/construction/heal_tower_test.*`, `scripts/test/heal_tower_test.ps1`, `tools/test/test_wp24_heal_tower.py` (11/11); `construction.README.md` §5.1, `economy.README.md` |

**Open:** placeholder icon (gold tower set). ~~optional range ring~~ done in CP-40.

### CP-31 — Hunter sword swing (WP-11)

| Item | Status | Evidence |
| --- | --- | --- |
| `WeaponPivot` + `Sword` (`Weapon_sword.png`) on Hunter | Done | `src/units/hunter/hunter.tscn`, `src/units/hunter/hunter_weapon.gd` |
| Tween arc aimed at target, duration `min(0.2, attack_interval)` | Done | `hunter_weapon.gd` |
| Host plays locally + unreliable `_rpc_play_swing` to connected peers; units without weapon skip | Done | `unit.gd` `_perform_melee` / `_broadcast_swing` |
| Damage timing / authority unchanged | Done | swing call only, no combat changes |
| Tests + docs | Done | `tools/test/test_wp11_swing.py` (9/9); `gameplay.README.md` §5.1 |

**Open:** no sprite flip when aiming left; not tested with real connected peers; optional impact flash not done.

---

## CP-32 … CP-40 — Feedback batch 2026-11-29

**Verification:** every item below was run in Godot 4.7.2 headless through `integration_test.cmd` (import, Python checks, all automated test scenes, multiplayer smoke test with 3 bots, Web export + serve check) — green at the end of the batch. Not checked visually in the editor or in a real multiplayer match; remote clients receiving the command queue are not covered (bots do not build).

### CP-33 — Balance data in `.tres`

| Item | Status | Evidence |
| --- | --- | --- |
| One `.tres` per thing, named after it, under `balance/` (`buildings/`, `units/`, `skills/`, `shop/` + `shop/items/`, `progression/`, `rules/`) | Done | moved from `src/**/defs`, `*_config.tres`; all paths updated |
| Per-level tables `cost_per_level` / `hp_per_level` / `build_seconds_per_level` (entry 0 = level 1; formula fallback when empty) | Done | `src/buildings/building_def.gd`, `balance/buildings/*.tres` |
| Shop items, Hunter level-up options / rarities, XP curve as data | Done | `ShopItemDef` / `ShopCatalogDef`, `HunterLevelUpConfig` / `LevelUpStatOption` / `LevelUpRarity`, `XpCurveConfig` |
| Inspector groups per building kind; other kinds' fields hidden (still saved) | Done | `building_def.gd` (`@tool`, `_validate_property`, `property_kind`) |
| Data integrity test (loads, file name = id, table length = `max_level`, no `= null`, no other-kind fields set) | Done | `tests/balance/balance_data_test.*` |
| Offline tests read values like Godot loads them (script defaults + `.tres`), robust to editor saves | Done | `tools/test/godot_resource.py` |

### CP-34 — One-command integration test

| Item | Status | Evidence |
| --- | --- | --- |
| `integration_test.cmd` / `scripts/integration_test.ps1`: import, Python checks, all automated scenes, smoke test, Web export + serve check; exit 0 = green | Done | root `integration_test.cmd`; README "Testing" |
| Godot path remembered (`godot_path.local`, gitignored); no pause when run from a terminal | Done | `scripts/integration_test.ps1` |
| Logs only for failures, summary in `build/test-reports/`; smoke reports moved out of `tests/` | Done | `scripts/test/smoke_test.ps1`, `.gitignore` |
| Web export check (files, MIME types, retries; optional `-Browser` boot via Playwright) | Done | `scripts/test/web_export_check.py` |
| 5 long-failing tests fixed — all stale tests, not game bugs | Done | see the "Resolved 2026-11-29" note above |
| Committed junk removed (`match.tscn….tmp` with a duplicate scene UID, `__pycache__`) | Done | `.gitignore` |

### CP-35 — Command chaining rules (WP-25 follow-ups)

| Item | Status | Evidence |
| --- | --- | --- |
| One queue for waypoints, attacks and build sites; Shift/Ctrl appends, plain commands replace | Done | `src/units/unit/unit.gd` `_command_queue` |
| Chained commands wait for the running action: plain move (adopted as queue head), attack (until target dead / gone), attack-move (until arrival), repair (until full), build walk | Done | `_running_action_blocks_queue`, `_adopt_direct_move` |
| Shift+RMB on an enemy unit / structure queues an attack (red ring) | Done | `_server_chain_attack`, `_submit_chain_attack` |
| Red Shift+A legs are real attack-moves (engage everything in range on the way); green legs never stop | Done | `_server_tick_queue` |
| Dotted chain path only for chains; a plain placement shows just the site outline | Done | `MoveChainVisual.show_path` |
| Tests | Done | `tests/navigation/chain_attack_test.*` (real physics), `build_order_test`, `repair_skill_test` |

### CP-36 — Hunter level-up popup beside the selection panel

| Item | Status | Evidence |
| --- | --- | --- |
| Selection panel (level ring, stats, Seek) centred on screen | Done | `game/match/hud.gd` `_layout_chrome` |
| `HunterUpgradePanel` 548×200, directly right of the selection panel (stacks above it only if too narrow) | Done | `hud.gd`, `ui/hud/hunter_upgrade_panel.tscn` |
| Compact `StatUpgradeCard` mode (172×146) for the popup; Item Shop keeps full-size cards; header 18 / 14 pt | Done | `ui/hud/widgets/stat_upgrade_card.gd` |
| Fit test with the longest stat names, Legendary values and header texts | Done | `tests/hud/stat_upgrade_card_test.gd` |

### CP-37 — Destroy confirm `D`, `D`

| Item | Status | Evidence |
| --- | --- | --- |
| `[D] Yes` / `[N] No`; `D` or Enter confirms, `N` / Esc cancels, `Y` does nothing; the opening `D` is not counted | Done | `ui/hud/building_panel/building_panel.{gd,tscn}`, `building_panel_wp21_test` |

### CP-38 — Item Shop on the minimap

| Item | Status | Evidence |
| --- | --- | --- |
| Yellow neutral marker for every viewer once any part of the shop footprint was seen; stays afterwards; always shown with fog off | Done | `ui/hud/minimap/minimap_dots.gd`, `VisionKnowledge.rect_has_explored`, `vision_test` |

### CP-39 — GDScript warnings cleared

| Item | Status | Evidence |
| --- | --- | --- |
| 48 load-time warnings fixed (integer division, int→enum casts, shadowed names, unused vars, static calls on autoloads) with identical behaviour | Done | 0 warnings when loading all 115 scripts with `--debug` |

**Open:** `skill_icons.gd` triangle bounds truncate floats (`int()`), kept pixel-identical on purpose; `minf` / `maxf` was probably intended.

### CP-40 — Heal Tower: radius ring + focused healing

| Item | Status | Evidence |
| --- | --- | --- |
| Heal radius circle while the Heal Tower is selected and around the build ghost while placing | Done | `src/fx/range_ring.gd`, `Building._refresh_heal_range_ring`, `BuildGhost.set_effect_radius` |
| One Wall per pulse — originally the most damaged; since CP-41 the nearest damaged Wall (or the focus) | Done | `Building.heal_pulse_targets` |
| Extra targets unlocked by level: 2 from Lv 10, 3 from Lv 18 | Done | `heal_extra_target_levels` in `balance/buildings/heal_tower.tres`, `BuildingDef.heal_target_count_for_level` |
| Panels show radius + target count, tooltip names the next unlock | Done | `src/buildings/heal_targets_text.gd`, `building_panel.gd`, `selection_panel.gd` |
| Tests + docs | Done | `heal_tower_test` (single target, unlocks, ring), `test_wp24_heal_tower.py`; `construction.README.md` §5.1 |

### CP-41 — Heal Tower focus (right-click)

| Item | Status | Evidence |
| --- | --- | --- |
| Default target = nearest damaged Wall in range | Done | `Building.heal_pulse_targets` |
| RMB on an own Wall in range (Heal Tower selected) sets the focus for every selected Heal Tower that reaches it; RMB the ground resets | Done | `ui/hud/building_panel/building_panel.gd` `_handle_heal_focus_click` |
| Focus healed first while damaged, kept while full, dropped if the Wall dies | Done | `Building.heal_focus` / `can_heal_focus` / `set_heal_focus` |
| Host validation (own tower, own Wall, in range) + replicated `heal_focus_name` | Done | `ConstructionManager.request_heal_focus`, `src/buildings/building.tscn` sync config |
| Dashed line + ring to the focus while selected; green click marker; tooltip hint | Done | `src/fx/range_ring.gd`, `src/buildings/heal_targets_text.gd` |
| Tests | Done | `heal_tower_test` (default, focus, host validation), `building_panel_wp21_test` (RMB set / reset) |

### CP-42 — Heal Tower heals every own structure

| Item | Status | Evidence |
| --- | --- | --- |
| Heal targets = every own finished damaged structure in range (Walls, Towers, Crystal Mines, other Heal Towers), never the tower itself | Done | `Building.heal_targets` |
| RMB focus on any own structure in range (not the tower itself) | Done | `Building.can_heal_focus`, `building_panel.gd` `heal_focus_structure_at` |
| Runner repair and Heal Tower heal the same target at the same time (verified: 40 HP repair + 12 HP pulses in 2 s) | Done | no lock between `RepairSkill` and the pulse; both call `Building.repair` |
| Panel texts "N targets", "Heal per pulse (each target)" | Done | `heal_targets_text.gd`, `building_panel.gd`, `selection_panel.gd` |
| Tests | Done | `heal_tower_test` (all kinds healed, no self-heal, Tower focus), `test_wp24_heal_tower.py` |

### CP-43 — Runner repair in dense wall layouts — reverted

Tried on 2026-11-29 and reverted on request the same day. With Walls side by side some could not be repaired (reproduced with real physics: a mid-row Wall approached from the row end, and the enclosed centre of a 3×3 block): the straight-line walk target lay inside the neighbouring Wall, and the centre-based reach never spans a neighbour. The fix (reach measured to the footprint edge + nearest free stand point) was removed again; repair is centre-based as before. Better pathfinding was discussed as the general fix (it would also cover moves, building and Hunter attacks, but not a fully enclosed Wall) and postponed.

---

## CP-45, CP-50 … CP-53 — Progression rework 2026-11-30 … 12-02

**Requirements:** `docs/progression_rework.README.md` (Lastenheft §3–§9). **Verification:** every item was run in Godot 4.7.2 headless through `integration_test.cmd` (import, Python checks, all automated test scenes, multiplayer smoke test host + 3 bots, Web export + serve check); last full run on `e2c662c`: **49 passed, 0 failed, 4 skipped** (interactive sandboxes). UI pieces were checked by rendering temporary scenes to PNG (deleted afterwards). **Not done:** a real playtest, browser validation (Node missing on the dev machine), a multiplayer match with human clients. Work was split over parallel agents in git worktrees and merged; resume / merge recipe in `tasks/session_handoff.README.md`.

### CP-50 — Hunter rework: skills per level + item shop (WP-32)

| Item | Status | Evidence |
| --- | --- | --- |
| Max level 18; XP curve 200 × 1.2^(L−1); XP 0.15 / damage on structures, 1.0 on Runners; XP stops at the cap | Done | `balance/progression/xp_curve.tres`, `src/progression/xp_progress.gd` |
| Fixed growth per level (+22 HP, +1.8 melee damage, +0.25 regen), Hunter base HP 160 | Done | `balance/units/hunter.tres`, `RoleConfig.*_per_level`, `Unit._apply_level_growth` |
| One skill point per level; basic skills ≤ ceil(level / 2) ranks, ultimate at Lv 6 / 11 / 16; host-validated | Done | `src/skills/hunter_skills.gd`, `Unit._server_rank_up_skill` |
| Skill pool of six, loadout = 3 basics (Q/W/E, pool order) + 1 ultimate (R); every loadout costs exactly 18 points | Done | `HunterSkills` (`BASIC_POOL`, `ULTIMATE_POOL`, `is_valid_loadout`), `balance/skills/*.tres` |
| Skills: Seek (ranked), Sprint, Breaker, Plunder (×2–3 Crystals from damage), Frenzy (attack speed + lifesteal), Phase (invulnerable, no attacks, see-through) | Done | `Unit._server_cast_skill`, `HealthComponent.invulnerable`, `Unit.crystal_multiplier` |
| Loadout picker during the Runner preparation (cards, slot colours, keys), roster entry `skills`, fixed once the Hunter phase starts; sandbox re-pick | Done | `ui/hud/hunter_loadout_panel.*`, `GameManager.request_hunter_loadout` / `hunter_loadout` |
| Level-up popup: 4 compact skill cards (StatUpgradeCard look), keys 1–4 (not Ctrl / Alt) | Done | `ui/hud/hunter_upgrade_panel.*`, `Unit._handle_skill_hotkey` |
| Skill bar Q/W/E/R in the selection panel: key badge, rank pips, cooldown sweep, effect timer, click = cast | Done | `ui/hud/hunter_skill_bar.*`, `ui/hud/widgets/skill_slot_button.gd` |
| Regeneration in its own third stat column (units only) | Done | `ui/hud/selection_panel/selection_panel.*` |
| Item Shop: 6 items × 3 levels (Siege Hammer, Blade, Armor, Bloodthirst, Boots, Vitality), sell = last level's price, `STRUCTURE_DAMAGE` stat | Done | `balance/shop/items/*.tres`, `src/shop/shop_catalog.gd`, `StatBlock.Stat.STRUCTURE_DAMAGE`, `ui/hud/item_shop_panel/*` |
| Hunter Crystals: 0.05 / damage; farm rate `+X/s` (last 5 s) in the resource bar, no world numbers | Done | `Unit.farm_rate` (replicated), `ui/hud/resource_bar/*` |
| Sandbox Test panel: Hunter level − / + / Lv 1 / Max, Choose skills, Reset skills, No skill cooldowns, Instant build | Done | `game/sandbox/sandbox_panel.gd`, `Unit.debug_set_level`, `GameManager.debug_*` |
| Random level-up cards, rarity and Luck removed | Done | `git rm` of `hunter_upgrade_progression.gd`, `level_up_*`, `hunter_level_up.tres` |
| Tests | Done | `hunter_skills_test`, `hunter_skill_bar_test`, `item_shop_test`, `stat_upgrade_card_test`, `balance_data_test`, Python `test_cp23`, `test_wp14`, `test_wp22`, `test_wp23` |

### CP-52 — Hunter bot uses skills, skill points and the shop (WP-34)

| Item | Status | Evidence |
| --- | --- | --- |
| Point order: ultimate when it opens, then Breaker → Plunder → Sprint → Seek (skills not in the loadout skipped) | Done | `src/units/bot/hunter_bot_brain.gd` |
| Casts by situation (Phase on low HP + recent damage, Seek without a Runner target, Breaker / Frenzy in range, Plunder on structures, Sprint on long chases) via the client request path | Done | `Unit._hunter_bot_tick` |
| Shopping trips: cheapest affordable next level, only out of combat, abort on damage / after 25 s, retry after 45 s | Done | `HunterBotBrain` |
| Smoke run requires the bot to raise a skill over the network (casting only reported) | Done | `scripts/test/smoke_test.ps1` |
| Tests + docs | Done | `tests/bots/hunter_bot_brain_test`, `docs/project_architecture.README.md` §9.1 |

**Open:** shopping only covered by the host-flow test (too few Crystals in a smoke run); straight-line walk to the shop can stick on Walls until WP-26.

### CP-53 — Readable Hunter skills: world effects + status icons (WP-35)

| Item | Status | Evidence |
| --- | --- | --- |
| Effects on every peer from replicated `skill_active` / `skill_loadout`: Sprint afterimages, Breaker blade glow, Frenzy aura, Plunder sparkles, Phase shimmer (+ existing alpha); Seek caster-only | Done | `src/skills/skill_effects.gd`, `HunterWeapon` glow |
| Status-icon row above the Hunter for running effects (hidden with the unit by fog) | Done | `SkillEffects` |
| Tests + docs | Done | `tests/skills/skill_effects_test`, `docs/ui_audio.README.md` §7 |

**Open:** no cast sounds (SoundManager only has global one-shots); 18 px icons only checked at 2.5× zoom.

### CP-51 — Runner curves, plain upgrades, structure bounty, item prices (WP-33, H-22, H-23)

| Item | Status | Evidence |
| --- | --- | --- |
| Crystal Mine curve "M": 2, 3, 5, 8, 13, 20, 32, 50, 80, 128, 200 per 2 s tick; payback rises every level (60 s Lv 2 → 169 s Lv 11; Lv 3 costs 65 instead of 55 for that) | Done | `balance/buildings/crystal_mine.tres`, `tests/balance/balance_curve_test` (A-1) |
| Wall cost ×1.6 / HP ×1.2; Tower cost ×1.6, +15 % damage per level; Heal Tower cost ×1.6, +15 % heal per level, one target | Done | `balance/buildings/*.tres`, `Building` |
| Tower / Heal Tower picks removed; plain `[W]/[T]/[C]/[H] Upgrade` | Done | `ui/hud/building_panel/*`, `ConstructionManager.request_upgrade` |
| Early Tower vs Hunter (A-3): a fresh Hunter dies under one Lv 1 Tower after 13.0 s, before he breaks Wall + Tower (19.2 s) | Done | `balance_curve_test` |
| Structure bounty: `round(15 + 0.3 × invested)` on destruction (Lv 1 Wall 17, Lv 10 Wall 452, Lv 11 Mine ~4 140); owner demolish within 10 s still pays; repair / heal / shields never add bounty; gold `+N` pop for the Hunter only | Done | `GameManager.award_structure_bounty` / `structure_bounty_for` / `bounty_route`, `Building.invested_crystals` / `server_demolish`, `balance/rules/economy.tres`, `tests/construction/structure_bounty_test` |
| Item prices 100 / 500 / 2500 per level | Done | `balance/shop/items/*.tres` |
| WP-27 draft data in, unwired until CP-45 | Done | `src/research/*`, `balance/research/*` |

**Open:** prices and bounty share still to calibrate in a playtest (WP-36 / WP-37); bounty for killing a Runner undecided.

### CP-45 — Research Center + 12 research (WP-27)

| Item | Status | Evidence |
| --- | --- | --- |
| Research Center: key `R`, 2 × 2, one per player, 3 levels (80 / 400 / 1500) → research tiers 1–3; placeholder art | Done | `balance/buildings/research_center.tres`, `src/buildings/research_center.tscn`, `ConstructionManager.is_capped` |
| Research flow host-authoritative: start (tier, requirement, max level, one at a time, not while built, price), replicated countdown, finish → `GameManager.set_research_level`; cancel / destroy / demolish refunds 50 %; research survives the center | Done | `src/research/research_lab.gd`, `ConstructionManager.request_start_research` / `request_cancel_research`, `building.tscn` sync 8–10 |
| Research panel (`E`): tabs Tower / Base / Character, StatUpgradeCards, locked reasons, progress strip, cancel | Done | `ui/hud/research_panel/*` |
| Tower specialization `[1]–[4]`, free, once, never switched; host-validated | Done | `Building.tower_spec` / `can_specialize`, `ConstructionManager.request_specialize`, building panel |
| Focus (damage ramp, reset on target switch), Frost (slow move + attack), Wound (cut regen + lifesteal chance incl. Frenzy), Warden (range); Frost / Wound replicated on the Hunter with a tint (blue / red / purple); F-9 | Done | `src/research/tower_specialization.gd`, `src/units/status/hunter_status.gd`, `unit.tscn` sync 10–13 |
| Wall Shield (20 / 35 / 50 % max HP, F-9), Emergency Heal (burst below 35 %, 15 s cooldown), Shield Restore (pulses refill shields), Repair Efficiency (+25 / 50 / 75 %) | Done | `src/research/base_research_effects.gd`, `Building`, `ShieldComponent.restore` |
| Toughness, First Aid (after 5 s), Light Feet (only without a Hunter within 600 px, A-5), Dodge Roll (`Space`, 150 px / 0.25 s, cooldown 20 / 16 / 12 s, walls stop it, HUD slot) | Done | `src/research/runner_research_effects.gd`, `src/skills/dodge_roll.gd`, `ui/hud/runner_dodge_slot.gd` |
| Tests + docs | Done | `tests/research/{research_center,tower_research,base_research,runner_research}_test`, `tower_spec_test`, `balance_data_test` (12 research), `tools/test/test_wp27_research_ui.py`; `docs/research.README.md`, `controls.README.md`, `construction.README.md`, `stats.README.md` |

**Open:** Research Center art is a placeholder; Frost / Wound have a tint but no status icons; clicking the Dodge slot while standing still does nothing (Space rolls toward the cursor); research values unverified in play.

### CP-56 / CP-57 — Left HUD docks: Item Shop + Research (WP-40, WP-41)

| Item | Status | Evidence |
| --- | --- | --- |
| Shared left dock: 16–376 px, y 136 … bottom −222 (clear of status line, match timer, minimap), no full-screen dim, root ignores the mouse; one dock at a time; x 288 while the sandbox chrome column is visible | Done | `ui/hud/widgets/hud_dock.gd`, both panel scenes |
| Slim 340×48 row: icon, name + `Lv N`, headline + detail, price green / red; same setter API as `StatUpgradeCard` | Done | `ui/hud/widgets/upgrade_row.gd` |
| Shop closes on world RMB **and the RMB still moves** (closed in `_input` before the unit's `_unhandled_input`), on world LMB, RMB on the dock, Esc, ×, walking out of `ItemShop.interaction_reach()` + 24 px | Done | `ui/hud/item_shop_panel/item_shop_panel.gd` |
| Research dock follows the selection: exactly one own center selected → open; any other selection / empty click → closed; Esc, RMB on the dock, × | Done | `ui/hud/research_panel/research_panel.gd` (`SelectionManager.selection_changed`) |
| Tests + docs | Done | `tests/hud/hud_dock_test` (real clicks via `Viewport.push_input`, incl. sandbox shift), `research_center_test`, `test_wp22_cards.py`, `test_cp24_shop_scale.py`; `controls.README.md`, `research.README.md` §3, `economy.README.md` §4, `ui_audio.README.md` §6, `construction.README.md` |

**Open:** not playtested; the dock keeps its full height even with few rows; `HunterLoadoutPanel` is still modal.

### CP-58 — Rebalance ×10 + flatter structure curves; Tower spec as a stat

| Item | Status | Evidence |
| --- | --- | --- |
| Crystal numbers ×10: start 200, shop 1000 / 5000 / 25000, research ×10, Research Center 800 / 4000 / 15000, bounty base 150, sandbox 1,000,000 | Done | `balance/rules/economy.tres`, `balance/shop/items/*`, `balance/research/*`, `balance/buildings/research_center.tres`, `GameManager.SANDBOX_CRYSTALS` |
| Hunter income 1.0 per damage (×10 and ×2 on top) | Done | `balance/rules/economy.tres` |
| Crystal Mine 20 … 540 per 2 s (270 / s at Lv 11), cost 160 … 26,000, payback 70 → 400 s; maxed after 12.9 min all-in / 18.4 min with 30 % elsewhere | Done | `balance/buildings/crystal_mine.tres`, `balance_curve_test` A-1 / E-1 |
| Wall / Tower / Heal Tower: cost ×1.35, max Lv 12, Wall HP ×1.25, Tower damage ×1.2, Heal ×1.2; Lv 12 in total 8,130 / 24,435 / 30,535 = 30 / 91 / 113 s of a max Mine | Done | `balance/buildings/*.tres`, `balance_curve_test` E-2 |
| Tower specialization as a stat with its value (`Focus +50 % max damage`, `Frost -20 % speed`, …) + tooltip (level, value, duration, next level) in the selection and building panel | Done | `src/research/tower_spec_text.gd`, `selection_panel.gd`, `building_panel.gd`, `research_center_test` |
| Tests + docs | Done | updated literals in `building_economy_test`, `structure_bounty_test`, `heal_tower_test`, `tower_projectile_test`, `item_shop_test`, `stat_calculation_test`, `balance_data_test`, `hunter_skills_test`, `test_cp23`, `test_wp23`, `test_wp24`; `economy.README.md` §2–§4, `progression_rework.README.md` §3 / §4 / §5, `construction.README.md`, `controls.README.md` |

**Open:** not playtested; Hunter item prices vs the new income (≈ 28 Crystals/s while farming at Lv 1) to calibrate in WP-36 / WP-37.

### CP-54 — Volcano map as the default arena (WP-38)

| Item | Status | Evidence |
| --- | --- | --- |
| Map scene in `game/maps/volcano_map/` with art + script, instanced at (−3072, −2048); `Unit.MAP_BOUNDS = PlateauMap.WORLD_BOUNDS` (6144×4096) | Done | `volcano_map.{tscn,gd}`, `src/maps/plateau_map.gd`, `game/match/match.tscn` |
| Every obstacle body on layer `obstacle` (units and placement respect it) | Done | `volcano_map_test` |
| Generated cliff bands (80 px out, 120 px under the south rim), ramp rails, gate posts, gate lines (row of 5 on ramps 1 / 2, staircases of 7 / 3 on the diagonal ramps 3 / 4) | Done | `tools/volcano_map_terrain.py` (idempotent), `tools/volcano_map_overlay.py` |
| Runner body radius 14, Hunter 28 (own `CircleShape2D` per unit, sprite / weapon / head chrome scaled), Hunter melee range 82 | Done | `RoleConfig.body_radius`, `Unit._apply_body_size`, `balance/units/*.tres`, `lobby_and_selection_test` |
| Closed gate stops both bodies, one free cell lets only the Runner through, cliffs hold everywhere | Done | `volcano_map_test` flood fill (Runner / Hunter: open 81.9k / 77.7k samples, closed 63.1k / 60.0k, door 81.7k / 60.0k) |
| Spawns from `Spawns/Player1…4` / `Spawns/Hunter`, shop on `ShopSpot` (map centre is lava), sandbox Runner on the spawn furthest from the Hunter | Done | `match.gd`, `volcano_map_test`, smoke test |
| Minimap shows the map art (was tiling its texture) | Done | `ui/hud/minimap/minimap.tscn` |
| Old `arena_plateau` + tile pipeline tools removed; docs | Done | `docs/volcano_map.README.md`, README, gameplay / architecture / vision / ui_audio / controls / building READMEs |

**Open:** straight-line movement slides along cliff bands and the Hunter bot does not find ramps (WP-26 with terrain); no high-ground vision; not playtested.

### CP-59 — Rescale + mouse wheel zoom (follow-up to CP-54)

User feedback 2026-12-02: one Wall did not stop the Hunter on the ramp (by design the gates were 3–7 Walls). Decision: gates of 2–3 Walls, map smaller, figures bigger; wheel zoom down to a plateau with its surroundings.

| Item | Status | Evidence |
| --- | --- | --- |
| Map 3840×2560 (art ×2.5, hand data scaled 0.625), `PlateauMap` / `match.tscn` / minimap / grid follow | Done | `src/maps/plateau_map.gd`, `volcano_map.tscn`, `test_cp24_shop_scale.py` |
| Build cells 64 px; Runner r 22, Hunter r 40, Hunter melee 100 | Done | `construction_manager.gd`, `balance/units/*.tres`, `volcano_map_test` |
| Rims generated from the plateau shapes; Ramp 4 re-traced over the art (was half the stairs) | Done | `tools/volcano_map_terrain.py` |
| Gates of 2 Walls; the generator checks geometrically (4 px margin): open ramp passes the Hunter, full gate stops him, Runners get out through an end gap (ramp 4) or the door cell `gate_door` (ramps 1–3). Gate posts dropped (they made small open ramps too narrow for the Hunter) | Done | `tools/volcano_map_terrain.py`, `VolcanoMap.gate_door` |
| Physics: open → both up; all gates → Hunter on no plateau; gates with door free → Runner on every plateau, Hunter on none; probed: no single missing gate cell let the Hunter up | Done | `tests/maps/volcano_map_test` (8 px flood fill) |
| Mouse wheel zoom 0.5–1.5, 10 %/notch, eased, anchored at the cursor, only unhandled wheel (UI lists keep scrolling); externally set zoom sticks | Done | `game/camera/match_camera.gd`, `tests/camera/camera_zoom_test` |
| Docs | Done | `volcano_map.README.md` §2–§7, `building.README.md`, `controls.README.md` |

**Open:** the door cell is not marked in the game yet (players have to know it); straight-line movement / bot ramps (WP-26); not playtested.

### CP-60 — Build raster + footprint plates (commit `bad7d9b`)

User feedback 2026-12-02: while placing it was unclear which cells are free, and two neighbouring Towers showed a gap that looked walkable but was solid.

| Item | Status | Evidence |
| --- | --- | --- |
| Build raster while a structure is armed: 64 px cells in a round 13×13 block around the cursor, fading towards the edge | Done | `src/construction/build_grid_overlay.gd` (`BuildGridOverlay`, z 9, just below the ghost) |
| Green = a 1×1 footprint fits; darkened + red-hatched = blocked by terrain, lava, a structure or a unit (hatching because the map is red rock) | Done | `BuildGridOverlay._draw` / `_hatch` |
| Colours come from the real placement rules, ignoring only the builder's own body | Done | `ConstructionManager.cell_buildable` → `PlacementValidator.can_place` |
| Re-checked when the cursor enters another cell and every 0.25 s (units move) | Done | `BuildGridOverlay.REFRESH_SECONDS` |
| Owned by the BuildingPanel next to the BuildGhost; hidden together with the ghost (disarm, mode change) | Done | `building_panel.gd` (`_grid_overlay`, `_hide_ghost`) |
| Footprint plates: every structure with art stands on a dark plate with a 2 px outline, exactly the size of its collider; colliders stay on the grid | Done | `Building.FOOTPRINT_PLATE_COLOR` / `FOOTPRINT_EDGE_COLOR`, `_apply_footprint_edge` |
| Tests + docs | Done | `tests/construction/build_grid_overlay_test`; `construction.README.md` §2.1 |

**Open:** Tower art still covers only part of its 2×2 footprint (rework in WP-42); not playtested.

### CP-55 — Hunter recovery: regen ×2 + shop sanctuary ×10 (WP-39)

| Item | Status | Evidence |
| --- | --- | --- |
| Hunter regen 6.0 HP/s, +0.5 per level (Lv 1: 0 → 160 HP in ~27 s instead of ~53 s) | Done | `balance/units/hunter.tres` |
| Sanctuary: within 300 px of the Item Shop the final regen ×10 (Lv 1: 60 HP/s, full in ~3 s); Runners ×1 | Done | `RoleConfig.sanctuary_regen_multiplier`, `ItemShop.SANCTUARY_RADIUS` / `sanctuary_contains`, `Unit.sanctuary_regen_factor` |
| Only out of combat: the existing 3 s delay after a hit applies first; no overheal | Done | `Unit._regen` |
| No building in the sanctuary (host, ghost, build raster) | Done | `PlacementValidator.no_build_zones`, `ConstructionManager._ready` |
| Faint cyan ground ring around the shop | Done | `ItemShop._draw` |
| Tests + docs | Done | `item_shop_test` (`_test_sanctuary_regen`, `_test_sanctuary_blocks_building`), `stat_calculation_test`, `test_cp23_seek_build.py`; `stats.README.md`, `construction.README.md`, `volcano_map.README.md` §5, `progression_rework.README.md` H-4 |

**Open:** no status icon on the Hunter while the bonus is active; the bot does not go to the shop to heal (by decision); not playtested.

### CP-62 — Seek reveals a clicked area (WP-43)

User feedback 2026-12-02: Seek showed every Runner's direction with arrows; it should reveal a chosen area instead.

| Item | Status | Evidence |
| --- | --- | --- |
| `Q` / skill slot arms Seek (no cooldown yet); dashed reveal-radius ring at the cursor | Done | `HunterSkills` slot → `Unit.request_skill` → `SeekPresentation.begin_aiming`; `src/skills/seek_overlay.gd` |
| LMB on the world or minimap casts at that spot; RMB (still moves) / Esc / `Q` again cancel | Done | `SeekPresentation.cast_at`, `SelectionManager._handle_mouse_button` / `_handle_attack_move_key`, `MatchMinimap._gui_input` |
| Host validation (rank, cooldown, phase, finite target), target clamped onto the map, no cast range | Done | `Unit._server_cast_seek(target)`, `_submit_seek(target)`, `SeekSkill.clamp_target` |
| Reveal radius 250 / 275 / 300 / 325 / 350 px, duration 6–10 s, cooldown 40–24 s | Done | `balance/skills/seek.tres` (`value_per_rank`, `target = POINT`) |
| Caster-only: the reveal goes only to the Hunter's peer and becomes a temporary vision source that ignores cliff levels | Done | `_deliver_seek_started` / `_rpc_seek_started`, `VisionSystem._collect_sources` |
| Blue ring around the revealed area in the world (above the fog) and on the minimap | Done | `SeekOverlay`, `MinimapDots._draw_seek_reveal` |
| Runner arrows, position pushes and their RPC removed | Done | `seek_skill.gd`, `unit.gd`, `minimap_dots.gd` |
| Bot casts Seek at the plateaus in turn (no peeking at Runner positions) | Done | `Unit._bot_seek_target` |
| Reticle icon and tooltip text | Done | `SkillIcons.seek_icon`, `HunterSkills.rank_summary` |
| Tests + docs | Done | `tests/skills/seek_targeting_test` (real minimap input), `hunter_skills_test` (`_test_seek_reveals_a_clicked_area`), `vision_test` (`_test_seek_reveal_is_a_caster_only_source`), `repair_skill_test`, `test_cp23_seek_build.py`, `test_building_ui_polish.py`; `controls.README.md` §1.5, `minimap.README.md` §2.2.1, `progression_rework.README.md`, `vision.README.md` §3.1, `ui_audio.README.md`, `project_architecture.README.md` |

**Open:** balance of the radius / duration (WP-36 / WP-37); the world-click path is checked by calling `SelectionManager` directly (it ignores input under the headless display server); not playtested.

### CP-61 — Fog stops at cliffs, click markers above the fog, smaller minimap frame

User feedback 2026-12-02.

| Item | Status | Evidence |
| --- | --- | --- |
| Vision does not cross cliffs: a source reveals only its own level (lowland or plateau *k*); ramp *k* belongs to the lowland and plateau *k*; no high-ground advantage | Done | `VisionKnowledge.cell_levels` + `reveal_circle(…, level_mask)`, `VisionSystem.level_mask_at` / `set_terrain_levels`, `VolcanoMap.plateau_polygons` / `ramp_polygons`; `vision.README.md` §3.1 |
| Enemy units on another level stay hidden even inside the vision circle | Done | `VisionSystem.is_world_visible` (exact polygons) |
| The cell a source stands in is always lit (sources on a plateau rim) | Done | `VisionKnowledge.reveal_circle` |
| Move / attack / repair click markers (z 12) and the move chain (z 11) draw above the fog (z 10), so a click into the fog stays visible | Done | `src/fx/move_click_marker.gd`, `src/fx/move_chain_visual.gd`, `world_fog_overlay.gd` |
| Minimap camera frame at 60 % of the real view, centred on the camera | Done | `MinimapDots.VIEW_RECT_SCALE` / `camera_view_rect`; `minimap.README.md` §2.2 |
| Tests | Done | `vision_test` (`_test_vision_stops_at_cliffs`, `_test_minimap_camera_frame`), `volcano_map_test` (`_test_vision_levels`: ramp *i* touches plateau *i*), `move_click_marker_test` (z above the fog) |

**Open:** levels come from cell centres (64 px), so the fog edge along a rim is cell-quantized; the minimap frame no longer matches the exact view size (deliberate); not playtested.

---

## CP-06 — Sandbox, bots, tests

| Item | Status | Evidence |
| --- | --- | --- |
| Debug sandbox panel | Done | `game/sandbox/sandbox_panel.gd` |
| Top-left action bar (compact) + Runner/Hunter sample icons | Done | Host, bots, quick start, continue, skip, reset; headless **on by default** |
| Top-right Tests panel | Done | Open lobby / roles / game alone (clears sandbox action bar) |
| Stats (active) panel — combat buffs + XP | Done | Crit / LS / damage / regen / reset; **XP +50** for Hunter (CP-19 / CP-20) |
| Bottom-right status + scrollable GameLog | Done | Phase, peers, last action; `ScrollContainer` + `GameLog` history listener |
| Host, add bots, quick-start 1H+2R | Done | Sandbox actions |
| Skip preparation / reset / open s0–s2 alone | Done | Reset works online (host) and offline; deferred `force_open` lobby; null-safe unit multiplayer during teardown |
| Peer / role / phase inspection | Done | Sandbox refresh UI |
| Bot client: connect, vote, spawn, move, disconnect | Done | `tests/bots/bot_client.gd` |
| Hunter bot chase / attack behavior | Done | `Unit._hunter_bot_chase` (Runner bots still circle); buildings as targets (CP-18) |
| Multiplayer smoke test | Done | `scripts/test/smoke_test.ps1` |
| Session / stats / move / melee / selection test runners | Done | `scripts/test/*.ps1` |
| Offline HUD / XP / CP-23 / CP-24 Python checks | Done | `tools/test/test_hud_wp17.py`, `test_wp18_combat_fx.py`, `test_wp14_xp.py`, `test_cp23_seek_build.py`, `test_cp24_shop_scale.py` |
| Lobby + role-selection scene test | Done | `tests/session/lobby_and_selection_test.gd` |
| Full god-mode checklist (structures, crystals, fog, damage) | Partial | Networking-focused only |

**Doc owners:** `instructions.README.md` §4–§7, `project_architecture.README.md` §8–§10 (subset), `ui_audio.README.md` §6

---

## CP-07 — Architecture scaffolding present

| Present | Notes |
| --- | --- |
| `autoloads/` (+ `SettingsManager`, `SoundManager`) | Active |
| `src/units`, `src/navigation`, `src/stats`, `src/progression`, `src/match`, `src/logging`, `src/combat`, `src/components/health`, `src/selection`, `src/construction`, `src/buildings`, `src/fx`, `src/hud` | Active implementation |
| `game/match`, `assets/maps`, `game/sandbox`, `game/camera` | Active |
| `ui/lobby`, `ui/role_selection`, `ui/styles/`, `ui/widgets/` (+ `ui_kit`), `ui/hud/{health_bar,selection_panel,minimap,building_panel,resource_bar,hunter_skill_bar,item_shop_panel}` | Active (`portrait_xp_ring.gd` under selection_panel; skill bar CP-23 / WP-32; Item Shop CP-24) |
| `src/skills/` (repair + seek), `src/shop/` | Active |
| `default_bus_layout.tres` (Master → Music / SFX) | Wired in `project.godot` |
| `tests/{bots,session,stats,navigation,combat,construction,skills,fx}`, `scripts/test/`, `tools/test/` | Active |
| Web preset in `export_presets.cfg` | Present; export path / CI still open |
| GodotSteam addon | Removed | Networking is ENet-only |
| Empty leftover dirs (`components/`, `common/`, `data/`, …) | Legacy experimental code removed; not gameplay features |

---

## CP-12 — UI presentation, audio, and settings

| Item | Status | Evidence |
| --- | --- | --- |
| Audio bus layout Master → Music / SFX | Done | `default_bus_layout.tres` + `project.godot` `[audio]` |
| `SoundManager` playlist + SFX pool | Done | `autoloads/sound_manager.gd`; MP3 via raw bytes when imports invalid |
| Persistent playlist across scene changes | Done | `ensure_music()` / `play_music` only switches on track change |
| Boot music (osrs_bh1 → bh2 → bh3 loop) | Done | Deferred `ensure_music` from Settings / SoundManager |
| Volume + mute persisted | Done | `SettingsManager` → `user://settings.cfg` |
| Settings dock (gear) on lobby / roles / match | Done | `ui/widgets/settings_menu/` + `SettingsMenu.attach` |
| Animated buttons + UI click SFX | Done | `ui/widgets/animated_button/`, `SoundManager.play_ui` |
| Lobby branded card, ENet-only host/join | Done | `ui/lobby/lobby.tscn` + `.gd` + `ui/styles/` |
| Sandbox chrome non-overlapping layout | Done | Action TL / Tests TR / Status BR; HUD under action bar |
| Camera bound padding (overscroll) | Done | `MatchCamera.bound_padding` default `360` screen px |
| Config documented | Done | `docs/ui_audio.README.md`, `README.md` runtime section, `controls.README.md` §2.2 |

**Doc owners:** `ui_audio.README.md`, `controls.README.md` §2, root `README.md` runtime configuration

---

## CP-14 — Attack UX, shift-click chains, camera, sandbox polish

| Item | Status | Evidence |
| --- | --- | --- |
| Right-click attack on attackable (Hunter) + red entity flash | Done | `unit.gd` + `MoveClickMarker.ATTACK_COLOR` / `flash_attack_target_circle` |
| A then LMB attack-move + red ground marker | Done | `SelectionManager.attack_move_armed` |
| Shift+RMB green move chain (world + minimap) | Done | `issue_chain_append` + `MoveChainVisual.MOVE_COLOR` |
| Shift+A+LMB red attack-move chain (world + minimap); mixable with green | Done | `issue_attack_chain_append` |
| Chain path prioritizes over in-range auto-attack | Done | Active `_move_chain` skips combat acquire |
| Plain RMB / plain A+LMB cancels chain | Done | Clears visual + server waypoint queue |
| Minimap move / chain / attack-move / attack-chain | Done | `ui/hud/minimap/minimap.gd` |
| MMB camera drag; tuned edge-scroll exports | Done | `match_camera.gd` |
| Sandbox Reset + scrollable log | Done | `GameManager.reset_match` deferred lobby; `GameLog` UI buffer |
| Spec updates | Done | `controls.README.md`, `minimap.README.md` |

**Doc owners:** `controls.README.md` §1.2–§1.3 / §2, `minimap.README.md` §2.3

---

## First milestone verdict

Per `docs/instructions.README.md` Definition of Done, the **session + multiplayer technical skeleton is largely complete**. Basic melee combat, attack-move, shift-click move/attack chains, hunter-bot hunting, elimination/observer, free camera (edge-scroll + MMB drag), editor-previewable HUD shells (CP-13), and persistent UI/audio settings are also in.

Still open in `working_packages.README.md`: Hunter shop passive income, Runner shop catalog, minimap structure icons, cursors, SelectionPanel context-action buttons, deeper sandbox tools, CI/export, remaining WP-12 combat-resume DRY. FoW core is WP-05 (editor run still open). Grid building foundation is CP-11; UI/audio/settings presentation is CP-12; editor-preview scenes are CP-13; attack/chain UX is CP-14; match-integrated construction + Crystal economy is CP-15; crystal rebalance / tower projectiles / wall shield / repair is CP-16 (editor pass open); HUD overhaul is CP-17 (editor pass open); Hunter structure melee + floating numbers is CP-18 (editor pass open); Hunter XP + portrait XP ring is CP-19; level-up rewards CP-21; Seek + build hotkeys CP-23; map scale + Item Shop CP-24; safe leftover/DRY cleanup landed (this pass).
