# Construction

## 1. Overview

The Runner Team can construct and upgrade structures using Crystals.

Initial structure types are:

- Crystal Mine
- Wall
- Tower
- Heal Tower (heals own Walls, §5.1)

Construction rules are separate from economy, combat, stats, and UI presentation.

## 2. Building Placement

Selecting a structure to build enters placement mode.

**Build UI gating (`HudMode`, WP-17):** placement buttons arm only while the local controllable unit is selected (`UNIT_BUILD`). Upgrade / Destroy / tower and heal picks appear only while an owned structure is selected (`BUILDING_MANAGE`). The two modes are mutually exclusive — never both at once. Rules live in `src/hud/hud_mode.gd`; the bottom-right panel is `ui/hud/building_panel/` (`is_armed` + `"building_ui"` group). Editor shells: `ui/hud/menus/build_menu.tscn` and `manage_menu.tscn`. Manage mode shows structure stats in a **2-column** grid; Upgrade / Destroy stay in a pinned footer. Every panel action is one shared widget, `HotkeyActionButton` (`ui/hud/widgets/hotkey_action_button.{tscn,gd}`, WP-21): caption `[Hotkey] Name`, optional icon, optional detail line (upgrade deltas `+HP` / `+Shield`, mine `+crystals/s`, tower pick `+10%`, heal pick `→ 7.2 HP` / `→ 0.83s`) and a crystal cost row (red when unaffordable); states normal / hover / disabled / armed (toggle). Labels trim with an ellipsis, so the 2×2 grids never overflow the 420 px panel. Optional AI art drops into `assets/sprites/buttons/ai/` (`PROMPTS.md`); until then the widget uses `BuildingIcons` / `StatIcons` and `ui/styles/button_*_style.tres`. Settings gear is **not** part of this panel (top-right dock).

Placement is **grid-based**. Footprint size in cells defines the structure hitbox. Live match cell size is **48 px** (`ConstructionManager.CELL_SIZE`). Collision layers, snap rules, and blocker checks are specified in `building.README.md`.

```text
Select Structure (UNIT_BUILD — local unit selected)
-> Enter Placement Mode (buttons or hotkeys W / T / C / H)
-> Show grid-snapped Placement Preview
-> Validate footprint (bounds + blocker layers; the builder's own body is ignored)
-> LMB on a valid position: the Runner gets a **build order** and exits placement mode;
   Shift/Ctrl+LMB **queues** the site after the current ones and stays armed (like move chains)
-> The Runner walks next to the site (outlined while pending)
-> On arrival: re-validate, Spend Required Crystals, Create Structure (hitbox = footprint cells)
-> Next queued site, if any
```

Invalid placement must not spend resources or create the structure.

Placement validation must at least consider:

- Build-grid bounds.
- Footprint cell coverage (size of the entity in cells).
- Collisions with obstacles, units, buildings, and destructibles (`building.README.md` §4–§5).
- **At most one Crystal Mine and one Research Center per player** (`ConstructionManager.owns_crystal_mine` / `owns_research_center`, both through `is_capped`; a queued site counts at click time; a structure queued for deletion no longer blocks a rebuild).
- **Walk-to-build:** there is no build range. A placement click gives the Runner a build order (`BuildOrder`, `src/construction/build_order.gd`); it walks until it stands next to the footprint (body outside it, within `BuildOrder.REACH` = 40 px of its edge) and the host then calls `ConstructionManager.place_now`, which re-validates and **only then spends the Crystals**. At click time the host checks the Runner gate, the mine cap (queued mines count), that the Runner can afford it now, and that the site is free apart from the builder. If someone stands on the site when the Runner arrives it retries for `BLOCKED_WAIT` (3 s) and then drops the order; an order it can no longer afford is dropped too. Build sites and Shift+RMB waypoints share **one command queue** (`Unit._command_queue`): Shift/Ctrl appends a site or waypoint after everything queued, in click order, and any plain command (move, attack, repair, a plain placement) or death replaces the whole queue — nothing was paid for unbuilt sites. The unit is never locked: it is free to take a new command at any time, and once a site is placed construction runs on the building, not the Runner. The owner sees queued sites as cyan footprint outlines — with the dotted shift-chain path only when the queue was built with Shift/Ctrl, never for a plain placement — (`MoveChainVisual`, fed by the host's queue; `controls.README.md` shift-click chain). A peer without a unit (headless build sandboxes) still builds instantly. Test: `tests/construction/build_order_test.tscn`.
- **No building in the shop sanctuary** (WP-39): a footprint that touches the 300 px circle around the Item Shop is rejected (`PlacementValidator.no_build_zones` ← `ItemShop.sanctuary_zones`), on the host, in the ghost and in the build raster alike, so Runners cannot deny the Hunter's recovery spot.
- Other gameplay-specific restrictions (spacing, ownership) as the map design develops.

Build grid (2 columns) while `UNIT_BUILD`: `[W] Wall` · `[T] Tower` / `[C] Mine` · `[H] Heal Tower` / `[R] Research` (Research Center, §5.2). While `BUILDING_MANAGE`: a plain `[W]` / `[T]` / `[C]` / `[H]` / `[R] Upgrade` (the kind's build key; there is no `U` key; WP-33 removed the Tower / Heal Tower stat picks). A Tower without a specialization additionally shows `[1] Focus` `[2] Frost` `[3] Wound` `[4] Warden` (WP-27 U-5, §5.2); a Research Center shows `[E] Research`. `[D] Destroy` swaps the footer to an inline **"Are you sure?"** row with `[D] Yes` / `[N] No`: `D` (again) / Enter confirms — so `D`, `D` destroys (`request_destroy` for every selected structure), `N` / Esc, a selection change or a HudMode change cancels, and every other hotkey is blocked while it shows. There is no `ConfirmationDialog`. Double-click an owned building to select all of that kind and upgrade / destroy them together. No prose hint labels in the panel — buttons carry the hotkeys (`controls.README.md` §1.6).

### 2.1. Build raster and footprint plates (2026-12-02)

- **Build raster:** while a structure is armed for placement, the 64 px build cells around the cursor are drawn, 13 cells across and fading towards the edge (`src/construction/build_grid_overlay.gd`, owned by the BuildingPanel next to the BuildGhost).
  - **Green:** a 1×1 footprint could go there.
  - **Darkened and red-hatched:** blocked by terrain, lava, a structure or a unit. The hatching is there because the map is red rock.
  - The colours come from the placement rules themselves (`ConstructionManager.cell_buildable` → `PlacementValidator`), ignoring only the builder's own body.
  - The raster is re-checked whenever the cursor moves to another cell, and every 0.25 s.
- **Footprint plates:** every structure with art stands on a dark base plate with an outline, exactly the size of its collider (`Building.FOOTPRINT_PLATE_COLOR`).
  - Tower / Mine art covers only 55–97 % of the footprint width.
  - Without the plate, two neighbouring Towers show a gap of up to ~58 px that looks walkable but is solid.
  - Colliders stay on the grid (predictable placement, ramp gates rely on it).

### 2.2. Wall places across the ramp top

The raster cannot close a slanted ramp: a gap stays at the side or the middle. So each ramp has three extra Wall places side by side across its top edge, turned with the ramp, the middle one exactly in the middle of the ramp.

- `ArenaMap.ramp_top_slots(ramp, cell_size)` takes them from the ramp and plateau polygons (a moved plateau takes them along). `ConstructionManager.add_ramp_slots` puts them into `BuildGrid.slots`; a slot has a key that looks like a cell far outside the map, so orders, RPCs and spawn data carry it as a plain anchor cell.
- Only for Walls (1 × 1). With the Wall selected the places show near the cursor and the ghost snaps to them (`snap_anchor`, `SLOT_SNAP`). The validator checks the turned footprint, so a slot overlapping an existing raster Wall is blocked.
- All three Walls close the ramp on foot; a Runner can still jump up the cliff (`controls.README.md` §4.1). The middle one left free is a door that only Runners fit through (`tests/maps/arena_maps_test`).

## 3. Crystal Mine

Crystal Mines are Runner economy structures.

They:

- Generate Crystals periodically.
- Have health.
- Can be attacked by the Hunter.
- Can be destroyed.
- Can be upgraded.
- Are limited to **one per player** (placement blocked and host-rejected if the owner already has a mine).

Crystal generation and upgrade economics are defined in `economy.README.md`.

## 4. Walls

Walls are defensive structures used to block or delay the Hunter.

Walls:

- Block movement.
- Have health.
- Can be attacked and destroyed by the Hunter.
- Can be upgraded.

Wall upgrades primarily increase survivability, such as maximum health.

```text
Wall Upgrade
-> Spend Crystals
-> Increase Wall Level
-> Apply Level Configuration
-> Increase Maximum Health
```

Exact costs and health values must be configurable.

A Wall has 300 HP at Lv 1 and 117,500 at Lv 12 (table and reason: `economy.README.md` §2.6) and costs ×1.35 more per level. A Wall has **no shield** until its owner researches "Wall Shield" at the Research Center (WP-27, `docs/research.README.md`; the old level-15 shield is removed). Then the shield is 20 / 35 / 50 % of the Wall's max HP at research level 1 / 2 / 3 (`Building._shield_for_level` → `BaseResearchEffects.wall_shield_for`), follows every Wall level-up, and reaches the Walls that already stand the moment the research finishes (F-9, `Building._on_research_changed`). When a shield exists it sits in front of the health: it absorbs damage first, only the overflow reaches health; it waits `shield_recharge_delay` seconds after the last hit, then refills `shield_recharge_per_second` of its maximum per second. Values live in `balance/buildings/wall.tres` (see `economy.README.md` §2.1).

Destroying a Wall must update navigation so that previously blocked paths can become available.

## 5. Towers

Towers provide offensive defense for the Runner Team.

Towers:

- Have health.
- Can be attacked and destroyed by the Hunter.
- Acquire valid Hunter targets according to their targeting rules.
- Attack according to their configured attack behavior.
- May be upgradeable.

A Tower fires a homing projectile at the nearest living Hunter in range, or at its **attack focus**: with own Tower(s) selected, **right-click a visible Hunter** in attack range (sword cursor). Every selected Tower that reaches him shoots him first. While he is out of range the Tower shoots the nearest Hunter, and the focus wins again once he returns. Right-click the ground to reset. The host validates the focus (`ConstructionManager.request_attack_focus`: own Tower, an attackable Hunter in range; it is stored as `attack.explicit_target`, host only), and a red click marker confirms the click. Damage is resolved when the shot is fired (`CombatDamage.resolve_ranged`), but applied only when the projectile lands; a target that dies or disappears in flight takes nothing. Its combat numbers come from a `StatSheet` seeded from `tower_base_stats` in `balance/buildings/tower.tres`. Its HP comes from `hp_for_level()` alone.

A Tower upgrade is a plain **Upgrade** (`[T]`, WP-33 R-3 / R-6 — the four stat picks are gone): each level multiplies the ranged damage by `tower_damage_growth` (×1.3, compounding — `BuildingDef.tower_damage_multiplier(level)`, applied as one PERCENT modifier and rebuilt from the replicated level on clients). Attack speed, range and crit stay at `tower_base_stats`; cost ×1.6, HP ×1.15 per level. The new damage arrives when the upgrade finishes, together with the level and its HP. **While upgrading a Tower does not attack** (2026-12-06): it fires no shots and accepts no attack focus (`Building._tick_tower`, `can_attack_focus` needs state IDLE); it keeps its vision, shield and HP, and the attack cooldown keeps running. Tower roles (Focus, Frost, Wound, Warden) come later as a researched specialization (WP-27).

A common defensive pattern is:

```text
Runner Area
-> Tower
-> Wall
-> Hunter Approach
```

Walls delay access while Towers apply pressure to the Hunter.

### 5.1. Heal Tower

The Heal Tower (`BuildingDef.Kind.HEAL_TOWER`, WP-24) is a 2×2 support structure that keeps the owner's structures standing — Walls, Towers, Crystal Mines and other Heal Towers (never itself), the same set a Runner can repair. Def: `balance/buildings/heal_tower.tres`; scene: `src/buildings/heal_tower.tscn` (an instance of `building.tscn`, like `tower.tscn`). Build key `[H]`, 4th slot of the build grid.

Heal Towers:

- Have health and can be attacked and destroyed by the Hunter (no shield).
- Heal in **pulses**: every `heal_interval` seconds (host only), **one** own, finished, damaged structure whose center lies within `heal_radius` px gets `heal_amount` HP — by default the **nearest** damaged one (`Building.heal_pulse_targets`). A Runner repairing the same structure adds its own repair on top (both heal at once).
- Can be given a **heal focus**: with the Heal Tower selected, **right-click an own structure in its radius** — it is healed first whenever it is damaged (a full focus is kept; the tower heals the nearest damaged structure meanwhile). Right-click the ground to reset. Works for every selected Heal Tower that has the target in range; a tower cannot focus itself. Host-validated (`ConstructionManager.request_heal_focus`: own tower, own structure, in range); `Building.heal_focus_name` is replicated, and the selected tower draws a dashed line + ring to its focus (`RangeRing`). A green click marker confirms the click.
- Heal **one structure per pulse at every level** (WP-33 R-4; the extra targets at Lv 10 / 18 are gone): `Building.heal_target_count()` is always 1.
- Show their **heal radius**: a green circle of `heal_radius` around the tower while it is selected (`RangeRing`, `Building._refresh_heal_range_ring`) and around the build ghost while one is being placed (`BuildGhost.set_effect_radius`).
- Heal through `Building.repair()` — HP only; structures still under their first construction are skipped (upgrading ones are healed). Ownership is the same `owner_peer_id` match `RepairSkill.can_repair` uses.
- Research (WP-27, `docs/research.README.md` Base tab): **Emergency Heal** — once per `cooldown` (15 s) per tower, the most-hurt own structure in the radius below 35 % HP gets 20 / 30 / 40 % of its max HP at once; **Shield Restore** (needs Wall Shield) — every pulse also refills the target's shield by 50 / 100 % of the pulse heal, and a Wall whose shield is not full counts as a heal target.
- Show one `FloatingNumber.Kind.REGEN` popup per healed structure per pulse (when ≥ 1 HP was restored).
- Stack: several Heal Towers in range of one structure all heal it (each picks its own target); Heal Towers heal each other, never themselves.
- Do not heal while under their own first construction; keep pulsing (at their current level) while upgrading.
- Upgrade with the plain **Upgrade** button `[H] Upgrade` (WP-33 R-4 / R-6; the old Amount / Frequency heal picks are gone). Each level multiplies the heal per pulse by `heal_amount_growth` (×1.2, compounding); the interval stays `heal_interval`; cost ×1.35, HP ×1.15, max level 12 (rebalance 2026-12-02). The new heal arrives when the upgrade finishes.

```text
amount(level) = heal_amount * heal_amount_growth^(level - 1)     # BuildingDef.heal_amount_for_level
interval      = heal_interval
```

```text
BuildingPanel [H] Upgrade -> ConstructionManager.request_upgrade(name)
-> host _server_upgrade: owner + can_upgrade -> try_spend_crystals -> begin_upgrade
-> _complete_construction: level + HP (+ the level's heal)

Building.server_tick (host only)
-> _tick_active -> _tick_heal(delta): _heal_pulse_timer += delta
-> every current_heal_interval(): _heal_pulse(current_heal_amount())
-> heal_targets(): own structures (not itself), finished, damaged, within heal_radius
-> heal_pulse_targets(): focus first (if damaged), then the nearest — heal_target_count() of them
-> structure.repair(amount * structure.toughness()) -> FloatingNumber.Kind.REGEN popup per structure (>= 1 HP)
```

Placeholder balance (confirm in playtest, `economy.README.md` §2.1): cost 30 at Lv 1, ×1.6 per level, max Lv 20, HP 300 ×1.15, `heal_radius` 220 px, `heal_amount` 6 HP per pulse, `heal_interval` 1.0 s (= 6 HP/s at Lv 1), `heal_amount_growth` 1.15. The SelectionPanel and the BuildingPanel stat rows show HP per pulse, the interval with pulses per second, and the radius with the target count (`220 · 1 target`; `HealTargetsText`). Headless test: `tests/construction/heal_tower_test.tscn` (`integration_test.cmd -Filter heal_tower`).

### 5.2. Research Center (WP-27)

The Runner's research building (`src/buildings/research_center.tscn`, `balance/buildings/research_center.tres`, kind `RESEARCH_CENTER`). Full rules, panel and research list: `docs/research.README.md`.

- Build key `R`, **one per player**, 2 × 2, 3 levels: cost 800 / 4000 / 15000 (×10 since 2026-12-02), HP 400 / 2800 / 17500, build time 12 / 20 / 30 s. Upgrade with `[R] Upgrade`; each level opens one research **tier**.
- Selecting the own center (or `[E] Research`) opens the research dock on the left edge, selecting anything else closes it (WP-41); one research runs at a time (its countdown is replicated on the building: `research_id`, `research_left`, `research_total`).
- Destroyed or demolished mid-research: the running research is refunded at `research_cancel_refund` (50 %). Finished research belongs to the player and is never lost.
- Tower specialization (`[1]`–`[4]` on an own Tower, `Building.tower_spec`): chosen once, free, after its research; the selection panel shows it on the Tower.
- HUD icon: picture of the 3D model (`ModelPictures`).

### 5.3. Crystal Extractor and Collector Hub

Late structures that have to be researched first; numbers and rules: `economy.README.md` §2.2 and §2.4.

- **Crystal Extractor** (`E`, 1 × 1, up to 4): the slots `+32 … +640` beside the button, or `1`–`6`, pick the tier that is placed. Its light goes from blue over violet to magenta with the tier (`StructureModel.energy_color`), and every tier adds parts.
- **Collector Hub** (`V`, 2 × 2, as many as researched): with the Hub selected, `V` builds a drone (`DroneFactory`; the bar above the Hub shows how far it is). Drones are units of their own beside the structures (`CollectorDrone`, spawned by `ConstructionManager.spawn_drone`; `DroneModel` shows them). Rules: `economy.README.md` §2.4.
- Neither is upgraded.

## 6. Structure Health and Destruction

All destructible structures expose health to the combat system.

```text
Structure takes damage (Building.apply_damage — the only entry point)
-> Wall shield absorbs first, if any
-> Reduce current health by the rest

current_health <= 0
-> Destroy structure
-> Remove gameplay functionality
-> Update navigation / world state where required
```

`apply_damage(amount, hunter_peer)` returns the damage actually applied (shield + health); the Hunter's Crystal income is paid on that value (`economy.README.md` §3.1). It also remembers the Hunter who hit (`hunter_peer`) and the seconds since: when that hit destroys the structure, the host pays him the **structure bounty** — 15 + 30 % of `Building.invested_crystals()` (`economy.README.md` §3.2, WP-32 H-22).

Hunter melee vs structures uses footprint-aware reach and an approach point outside the hitbox (`StructureMelee`; `controls.README.md` §1.2 / §5.1). Hit feedback includes local floating damage numbers (`FloatingNumber`; `controls.README.md` §5.2).

### 6.1. Voluntary destroy (Runner)

A Runner may destroy their own structures from:

- **BuildingPanel** `[D] Destroy` → inline "Are you sure?" → `[D] Yes` (D, D) (requires `HudMode.BUILDING_MANAGE` — owned building selected), or
- **`A` + left-click** on an own structure while their controllable unit is selected (`controls.README.md` §1.3). This path stays instant (no confirmation): it is already a deliberate two-step input.

Both paths call `ConstructionManager.request_destroy`. Host `_server_destroy` also runs `_can_build` (role / eliminated / phase), matching build and upgrade, and demolishes through `Building.server_demolish()`: if a Hunter hit the structure within `bounty_deny_window` (10 s), he still gets his bounty — demolishing never denies it (`economy.README.md` §3.2). When the building leaves the tree, `Building._exit_tree` notifies `SelectionManager.notify_entity_removed`, which clears the selection and auto-selects the local unit.

### 6.2. Repair

Runners can **repair** their own structures with the `repair` skill (`balance/skills/repair.tres`, rules in `src/skills/repair_skill.gd`). Right-clicking an own, damaged structure walks the Runner into reach and restores `value_per_second` HP per second until the structure is full (`controls.README.md` §1.2). Destroy is separate (§6.1).

The host validates every repair: Runner role, alive, owner of the structure, structure alive and damaged, and not under its first construction. Structures that are upgrading can be repaired. Repair restores health only; a wall's shield recharges on its own.

## 7. Structure Upgrades

Upgrade behavior should be driven by configuration rather than separate hard-coded logic for every upgrade level.

A structure upgrade can modify properties such as:

- Maximum health.
- Damage.
- Attack range.
- Generation output.
- Other structure-specific properties.

The relevant system owns the final behavior:

```text
Crystal Mine Upgrade [C] -> Economy configuration (curve M)
Wall Upgrade         [W] -> Structure / health configuration (HP table; shield only via research)
Tower Upgrade        [T] -> Structure / combat configuration (damage x1.3 per level)
Heal Tower Upgrade   [H] -> Structure / heal configuration (heal x1.2 per level, one target)
```

### 7.1. Requirements and Minerals

Higher levels can ask for other **own, finished** buildings and for Minerals (`economy.README.md` §2.3). Both are data in `balance/buildings/*.tres`: `upgrade_requirements` (a list of `BuildingRequirement`: `from_level`, `needs`, `needs_level`) and `minerals_per_level`.

| Structure | Needs from level | Minerals per level |
| --- | --- | --- |
| Wall | 5: Mine 3 · 8: Research Center 1 · 10: Research Center 2 | Lv 8–12: 1 / 2 / 3 / 4 / 6 |
| Tower | 4: Wall 3 · 6: Mine 4 · 8: Research Center 1 · 10: Research Center 2 | Lv 8–12: 3 / 4 / 6 / 8 / 12 |
| Heal Tower | 4: Tower 2 · 6: Mine 4 · 8: Research Center 1 · 10: Research Center 2 | Lv 8–12: 3 / 4 / 6 / 8 / 12 |
| Research Center | 2: Mine 5 · 3: Mine 7 | Lv 2 / 3: 10 / 25 |

The Crystal Mine needs nothing. `ConstructionManager.unmet_requirements` is the one rule for the host (`_server_upgrade`) and the building panel ("Needs …" on the Upgrade button). Requirements are checked only when an upgrade starts: a level already reached stays when the needed building falls.

Every kind upgrades with a plain Upgrade button whose key is its build key (WP-33 R-6); `ConstructionManager.request_upgrade(name)` takes no pick.

All of it lives in one `BuildingDef` per type (`balance/buildings/*.tres`); one `Building` script serves every type.
