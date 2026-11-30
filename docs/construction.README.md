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
- **At most one Crystal Mine per player** (`ConstructionManager.owns_crystal_mine`).
- **Walk-to-build:** there is no build range. A placement click gives the Runner a build order (`BuildOrder`, `src/construction/build_order.gd`); it walks until it stands next to the footprint (body outside it, within `BuildOrder.REACH` = 40 px of its edge) and the host then calls `ConstructionManager.place_now`, which re-validates and **only then spends the Crystals**. At click time the host checks the Runner gate, the mine cap (queued mines count), that the Runner can afford it now, and that the site is free apart from the builder. If someone stands on the site when the Runner arrives it retries for `BLOCKED_WAIT` (3 s) and then drops the order; an order it can no longer afford is dropped too. Build sites and Shift+RMB waypoints share **one command queue** (`Unit._command_queue`): Shift/Ctrl appends a site or waypoint after everything queued, in click order, and any plain command (move, attack, repair, a plain placement) or death replaces the whole queue — nothing was paid for unbuilt sites. The unit is never locked: it is free to take a new command at any time, and once a site is placed construction runs on the building, not the Runner. The owner sees queued sites as cyan footprint outlines — with the dotted shift-chain path only when the queue was built with Shift/Ctrl, never for a plain placement — (`MoveChainVisual`, fed by the host's queue; `controls.README.md` shift-click chain). A peer without a unit (headless build sandboxes) still builds instantly. Test: `tests/construction/build_order_test.tscn`.
- Other gameplay-specific restrictions (spacing, ownership) as the map design develops.

Build grid (2×2) while `UNIT_BUILD`: `[W] Wall` · `[T] Tower` / `[C] Mine` · `[H] Heal Tower`. While `BUILDING_MANAGE`: `[W] Upgrade` for Walls and `[C] Upgrade` for Crystal Mines (the kind's build key; there is no `U` key); Towers have no Upgrade button — `[1] Damage` `[2] Speed` `[3] Crit` `[4] Range` upgrade directly with that stat path as soon as a tower (or a group of towers) is selected; Heal Towers likewise only have `[1] Amount` `[2] Frequency` (§5.1). `[D] Destroy` swaps the footer to an inline **"Are you sure?"** row with `[D] Yes` / `[N] No`: `D` (again) / Enter confirms — so `D`, `D` destroys (`request_destroy` for every selected structure), `N` / Esc, a selection change or a HudMode change cancels, and every other hotkey is blocked while it shows. There is no `ConfirmationDialog`. Double-click an owned building to select all of that kind and upgrade / destroy them together. No prose hint labels in the panel — buttons carry the hotkeys (`controls.README.md` §1.6).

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

From `shield_unlock_level` (15) a Wall also carries a **shield** in front of its health. The shield absorbs damage first; only the overflow reaches health. It waits `shield_recharge_delay` seconds after the last hit, then refills `shield_recharge_per_second` of its maximum per second. The shield grows by `shield_growth` per level above the unlock. Values live in `balance/buildings/wall.tres` (see `economy.README.md` §2.1).

Destroying a Wall must update navigation so that previously blocked paths can become available.

## 5. Towers

Towers provide offensive defense for the Runner Team.

Towers:

- Have health.
- Can be attacked and destroyed by the Hunter.
- Acquire valid Hunter targets according to their targeting rules.
- Attack according to their configured attack behavior.
- May be upgradeable.

A Tower fires a homing projectile at the nearest living Hunter in range. Damage is resolved when the shot is fired (`CombatDamage.resolve_ranged`), but applied only when the projectile lands; a target that dies or disappears in flight takes nothing. Its combat numbers come from a `StatSheet` seeded from `tower_base_stats` in `balance/buildings/tower.tres` — never from a per-level damage curve. Its HP comes from `hp_for_level()` alone.

Every Tower upgrade requires one **stat pick**, chosen by the owner in the build panel:

| Path | Effect per pick |
| --- | --- |
| Damage | +`tower_damage_per_pick` of base ranged damage |
| Attack Speed | +`tower_attack_speed_per_pick` of base attack speed |
| Crit | +`tower_crit_chance_per_pick` crit chance and +`tower_crit_damage_per_pick` crit multiplier (flat) |
| Range | +`tower_range_per_pick` of base attack range |

Percentage picks on the same path sum rather than compound. The host validates the pick before spending anything, and the pick takes effect when the upgrade finishes — together with the new level and its HP — so a Tower never holds more picks than levels.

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
- Heal **more structures per pulse from set levels**: `heal_extra_target_levels` in `heal_tower.tres` (default `10, 18`) adds one target per unlock level reached — 1 target at Lv 1–9, 2 from Lv 10, 3 from Lv 18 (`BuildingDef.heal_target_count_for_level`), like the Wall shield unlock. The extra targets follow the same order (focus first, then the nearest damaged structures).
- Show their **heal radius**: a green circle of `heal_radius` around the tower while it is selected (`RangeRing`, `Building._refresh_heal_range_ring`) and around the build ghost while one is being placed (`BuildGhost.set_effect_radius`).
- Heal through `Building.repair()` — HP only, never the shield; structures still under their first construction are skipped (upgrading ones are healed). Ownership is the same `owner_peer_id` match `RepairSkill.can_repair` uses.
- Show one `FloatingNumber.Kind.REGEN` popup per healed structure per pulse (when ≥ 1 HP was restored).
- Stack: several Heal Towers in range of one structure all heal it (each picks its own target); Heal Towers heal each other, never themselves.
- Do not heal while under their own first construction; keep pulsing (with their current picks) while upgrading.
- Upgrade **only through a stat pick**, like Towers: every level-up requires exactly one `BuildingDef.HealPath` pick — `[1] Amount` (`AMOUNT`) or `[2] Frequency` (`FREQUENCY`). There is no plain Upgrade button and no `H` upgrade. The level-up itself raises HP, cost and build time as before; the heal numbers change **only** through the picks.

Picks (`Building.heal_picks`, one counter per `HealPath`, replicated like `tower_picks`):

```text
amount(a)   = heal_amount   * (1 + heal_amount_per_pick    * a)   a = AMOUNT picks
interval(f) = heal_interval / (1 + heal_frequency_per_pick * f)   f = FREQUENCY picks
```

Both steps are +20 % of the base and **sum** (three Amount picks are +60 %, not 1.2³). `HealPath` is a separate append-only enum next to `TowerPath` (not appended to it), so `TowerPath.size()` stays the tower pick count and a heal pick can never reach a combat Tower.

```text
BuildingPanel [1] / [2] (or the pick button) -> ConstructionManager.request_upgrade(name, path)
-> host _server_upgrade: owner + can_upgrade + upgrade_requires_pick / is_valid_upgrade_pick
   (rejected before any Crystal is spent) -> try_spend_crystals -> queue_upgrade_pick
-> _complete_construction: level + HP, heal_picks[path] += 1

Building.server_tick (host only)
-> _tick_active -> _tick_heal(delta): _heal_pulse_timer += delta
-> every current_heal_interval(): _heal_pulse(current_heal_amount())
-> heal_targets(): own structures (not itself), finished, damaged, within heal_radius
-> heal_pulse_targets(): focus first (if damaged), then the nearest — heal_target_count() of them
-> structure.repair(amount) -> FloatingNumber.Kind.REGEN popup per structure (>= 1 HP)
```

Placeholder balance (confirm in playtest, `economy.README.md` §2.1): cost 30 at Lv 1, ×1.8 per level, max Lv 20, HP 300 ×1.15, `heal_radius` 220 px, `heal_amount` 6 HP per pulse, `heal_interval` 1.0 s (= the old 6 HP/s at Lv 1), `heal_amount_per_pick` 0.2, `heal_frequency_per_pick` 0.2. The SelectionPanel and the BuildingPanel stat rows show HP per pulse, the interval with pulses per second, and the radius with the target count (`220 · 1 target`, tooltip names the next unlock level; `HealTargetsText`). Headless test: `tests/construction/heal_tower_test.tscn` (`scripts/test/heal_tower_test.ps1`).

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

`apply_damage()` returns the damage actually applied (shield + health); the Hunter's Crystal income is paid on that value (`economy.README.md` §3.1).

Hunter melee vs structures uses footprint-aware reach and an approach point outside the hitbox (`StructureMelee`; `controls.README.md` §1.2 / §5.1). Hit feedback includes local floating damage numbers (`FloatingNumber`; `controls.README.md` §5.2).

### 6.1. Voluntary destroy (Runner)

A Runner may destroy their own structures from:

- **BuildingPanel** `[D] Destroy` → inline "Are you sure?" → `[D] Yes` (D, D) (requires `HudMode.BUILDING_MANAGE` — owned building selected), or
- **`A` + left-click** on an own structure while their controllable unit is selected (`controls.README.md` §1.3). This path stays instant (no confirmation): it is already a deliberate two-step input.

Both paths call `ConstructionManager.request_destroy`. Host `_server_destroy` also runs `_can_build` (role / eliminated / phase), matching build and upgrade. When the building leaves the tree, `Building._exit_tree` notifies `SelectionManager.notify_entity_removed`, which clears the selection and auto-selects the local unit.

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
Crystal Mine Upgrade -> Economy configuration
Wall Upgrade         -> Structure / health configuration (+ shield from level 15)
Tower Upgrade        -> Structure / combat configuration (+ one stat pick per level)
Heal Tower Upgrade   -> Structure / heal configuration (+ one HealPath pick per level)
```

All of it lives in one `BuildingDef` per type (`balance/buildings/*.tres`); one `Building` script serves every type.
