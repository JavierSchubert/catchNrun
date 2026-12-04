# Sandbox

Owner of the single-player sandbox: the scenarios behind the lobby's **Sandbox** button, the
training dummies, and live balance editing. Everything here is a development tool. It must
never change what a real match does — the sandbox is only worth something as long as a number
measured in it is the number a match produces.

Related documents: `gameplay.README.md` (match flow and phases), `economy.README.md` (Crystals),
`project_architecture.README.md` (where code belongs), `ui_audio.README.md` (sandbox chrome
layout).

## 1. Principles

1. **The sandbox reuses the match, it does not simulate it.** A scenario only chooses the
   starting conditions of `game/match/match.tscn`: phase, Crystals, preparation time and which
   of the two characters you steer. Economy, combat, construction and research run the normal
   host-authoritative code.
2. **No sandbox value is a gameplay rule.** Balance lives in `balance/*.tres`, as everywhere
   else. The sandbox reads and writes those files' in-memory resources; it keeps no numbers of
   its own except its own dials (dummy HP, reset delay).
3. **Nothing leaks into a match.** The whole sandbox is gated by `GameManager.sandbox_mode`
   and `LaunchOptions.sandbox_enabled` (debug builds, `--sandbox`, web builds; never headless,
   never a bot).

## 2. Scenarios

Defined as plain data in `src/sandbox/sandbox_scenarios.gd`. The lobby's Sandbox button opens a
card picker (`ui/sandbox/scenario_picker.gd`); the in-match sandbox chrome has a **Scenario**
button that restarts into another one.

| Id | Title | Opens in | Crystals | You play | Dummies |
| --- | --- | --- | --- | --- | --- |
| `free` | Free play | Hunter phase | `EconomyConfig.starting_crystals` each (adjustable) | Runner (switchable) | – |
| `hunter_dummy` | Hunter training ground | Hunter phase | 1 000 000 each | Hunter | 3 |
| `early_game` | Early game | Runner preparation | `EconomyConfig.starting_crystals` | Runner | – |

- **Free play**: both characters on the map with the match's real starting Crystals, swap
  sides by clicking a character or using the Runner / Hunter buttons. For balancing the opening
  economy, the sandbox panel has a **Start Crystals** dial: **Apply & Restart** sets
  `EconomyConfig.starting_crystals` and restarts, **Default** restores the `.tres` value and
  restarts. The dial edits the balance value itself through `SandboxBalanceTuner` (it shows up
  as a change under All values → Economy and can be saved from there), so there is no second,
  sandbox-only number. It
  is shown only for scenarios that read the match starting Crystals (Free play, Early game).
- **Restart** resets the current scenario at any time: characters respawn, buildings are
  removed, Crystals go back to the scenario's start value.
- **Scenario** opens the card picker on a full-screen layer of its own; the god-mode panel
  shrinks to its header while it is open, so the cards are never covered.
- **Hunter training ground** drops you straight onto the Hunter with a ring of training dummies
  around the Hunter spawn. For trying skills, items, levels and the damage they really produce.
- **Early game** is a real match opening: the Runner's actual starting Crystals and the full
  `MatchConfig.runner_head_start_duration`. The Hunter spawns on his own when the timer runs
  out, exactly as in a match — switch to him and the first contact plays out for real.

A scenario holds no logic. `GameManager.prepare_sandbox(scenario_id)` reads the table and sets
up the roster; `match.gd` asks `SandboxScenarios.dummy_count()` whether to place dummies.
Adding a scenario means appending one Dictionary to `SandboxScenarios.DEFS` — picker, restart
and the `--sandbox-scenario=ID` command-line option follow by themselves.

```bash
# Straight into a scenario, no lobby
godot --path . -- --scene=sandbox --sandbox-scenario=hunter_dummy
```

## 3. Training dummies

`src/sandbox/training_dummy.gd` extends `Building`. That is the whole point: target
acquisition, attack-move, right-click attack, melee and projectile damage, crit and lifesteal
rolls, floating numbers, health bars and the Hunter's damage XP already work against
structures, so a dummy measures the real damage pipeline instead of a parallel one that could
drift away from it.

It differs from a normal structure in four ways:

| | Behaviour | Why |
| --- | --- | --- |
| Def | Built in code, not a `.tres` | `balance/buildings/` keeps exactly one file per real `BuildingDef.Kind`, so `balance_data_test` stays meaningful |
| Economy | `invested_crystals()` is 0, instant build, no upgrade | Hitting a dummy must not move the economy you are measuring |
| Death | Goes down for `reset_delay`, then returns at full HP | A training target you have to respawn is not a training target |
| Measurement | Records total damage and a rolling DPS over `DPS_WINDOW` (5 s) | The readout in the god-mode Inspect tab |

Placement (`src/sandbox/dummy_field.gd`) runs the normal `PlacementValidator`, so a dummy never
lands in lava, on a cliff or in the shop sanctuary. A blocked slot simply yields one dummy
fewer.

> **The one unusual pattern in this feature.** `training_dummy.tscn` inherits `building.tscn`
> *and replaces the root's script*. Nothing else in the project does that: `wall.tscn`,
> `tower.tscn` and the rest inherit `building.tscn` but only override `def`, because one
> `Building` script covers every kind through `def.kind`. The dummy needs a subclass for the
> two things a def cannot express — not dying, and recording damage. If a Godot re-save ever
> dropped that `script =` line, every dummy would silently become an ordinary Wall, so
> `SandboxDummyField.populate()` checks the cast and `tools/test/test_sandbox_wiring.py`
> guards the scene file.
>
> Two of the dummy's overrides are belt-and-braces rather than strictly required: its def has
> `base_cost = 0` and `max_level = 1`, so `invested_crystals()` is already 0 and
> `can_upgrade()` already false. They are kept explicit because "a dummy is worth no bounty"
> should be readable in the dummy, not inferred from a cost table.

Dials: select a dummy, god-mode panel → **Inspect**: **Dummy HP**, **Invincible**
(never goes down — for sustained DPS runs), **Reset dummies**, **Clear DPS**, plus the damage /
DPS readout. They are static, so they survive a sandbox restart.

## 4. Live balance values (Inspect / All values, F2)

The answer to "I want to try a different tower damage / upgrade cost / Hunter damage without
restarting". Both live in the god-mode panel (layout: `ui_audio.README.md` §6).

- **Inspect** follows what you select in the world (click a Tower → `tower.tres`, the Hunter →
  `hunter.tres`; nothing selected → the character you play), with that entity's actions on top
  (heal, destroy, Hunter level / skills, dummy dials) and a field filter.
- **All values** (`F2`; `F2` again or `Esc` goes back) lists every `.tres` under
  `res://balance/` in collapsible groups, with a search over file and field names — for values
  no entity on the map leads to (Economy, Match, Skills, Shop, Research). Discovered at
  runtime, not listed by hand — `src/sandbox/balance_catalog.gd` walks the directory and reads
  each resource's `@export` fields through `get_property_list()`. A balance field added to
  `BuildingDef`, `RoleConfig`, `SkillDef`, `ResearchDef` or `ShopItemDef` shows up by itself.
- **Values** appear in collapsible categories (`src/sandbox/balance_layout.gd`): Health,
  Combat, Movement & senses, Defense, Healing, Growth per level, one per table (HP per level,
  Cost per upgrade, …), Economy, Cost, Build time, General. A closed category shows a summary
  ("12 levels · 240 → 6.5k"), an edited value turns amber with "was X", the category shows
  "N changed". Nested StatBlocks (`base_stats`, `tower_base_stats`) are merged into the
  categories, so a Tower's damage sits under Combat next to its damage growth.
- **Each value once, where it takes effect.** A field the game does not read looks exactly like
  one it does — editing it changes nothing, the "my edit did nothing" trap. So it is hidden,
  with its reason, behind "N fields hidden":

  | Hidden | Why |
  | --- | --- |
  | `base_hp`, `hp_growth` / `base_cost`, `cost_growth` / build-time and mine-output formula fields | replaced by the filled per-level table (`BuildingDef.hp_for_level` & co. read the table first) |
  | `tower_base_stats.max_health` | mirror of HP level 1; tower HP comes from `hp_per_level` |
  | Tower `health_regeneration`, `movement_speed`, `melee_damage`, `structure_damage` | `Building` does not read them |
  | `RoleConfig.move_speed` | dead while `base_stats` is set — `base_stats.movement_speed` wins (`Unit._base_stats`) |
  | `RoleConfig.attack_interval` | dead while the base `attack_speed` is > 0 (`Unit._apply_derived_stats`) |
  | `base_stats.attack_range` on units | units use `RoleConfig.attack_range` |
  | `luck`, `magic_damage` | no gameplay code reads them |

  `tests/sandbox/balance_layout_test` checks that every stat is offered at most once.
- `BuildingDef` already hides the fields of other kinds from the Inspector, and that filter
  runs in-game too — so a Crystal Mine shows no tower fields here either. One owner for
  the filter, not two. Enum fields (`kind`, `role`) are identity, not balance, and are not
  offered.
- The footer says where an edit is live right now ("Live on 4 Towers") and has **Reset** (this
  file) and **Save to .tres**; All values adds **Reset all**.

### Why an edit takes effect immediately

`preload()` in the game and `load()` in the catalog both go through Godot's resource cache and
return **the same instance**. Writing to it changes what every later read returns: the next
build cost, the next tower shot, the next mine tick. There is no copy and therefore no second
source of truth. `tests/sandbox/balance_tuner_test` asserts exactly this identity, because the
whole tool stands or falls with it.

Two kinds of value need more than the write, and `SandboxBalanceTuner.apply_live()` does both:

- **Values baked in at spawn** — a structure's max HP, a unit's stat sheet — are re-seeded via
  `Building.debug_refresh_from_def()` and `Unit.debug_refresh_from_config()`. Damage already
  taken is kept as a share of max HP, so raising a Wall's HP does not quietly heal a wall the
  Hunter is chewing through. A fallen structure or character is skipped: reviving it would fire
  `died` a second time and pay the bounty twice. The share is measured against the max HP last
  applied, not the stat sheet — the sheet's StatBlock *is* the edited balance resource, so it
  already holds the new value (a full-health Runner used to drop to 100 / 150 after a max-health
  edit). `tests/sandbox/balance_live_test` places a real Tower and edits it and the Runner in a
  running sandbox.
- **Values cached in a static** — `CombatDamage`'s defense constant — are invalidated.

### Resetting and saving

- **Reset** (per file) and **Reset all** restore the value loaded from disk. The tuner
  snapshots every field the first time it is written, so a reset is exact.
- **Save to .tres** writes the changed files and is the *only* thing that touches disk. It is a
  separate, explicit step because most of what you try in a sandbox should not end up in the
  repository. It needs `res://` to be a real directory (editor or a build run from the project),
  not an exported game.

> **Caveat when saving:** Godot rewrites a `.tres` in its canonical form, which drops properties
> that equal their script default. `balance/buildings/tower.tres` is known to lose the explicit
> `tower_damage_growth = 1.15` line this way. Check `git diff` after saving.

Values that are only read once, when a match or sandbox is set up — `MatchConfig.min_players`,
`runner_head_start_duration`, `EconomyConfig.starting_crystals` — change the *next* sandbox
start, not the running one. Restart the sandbox (Scenario / Restart) to see them; for the
starting Crystals the sandbox panel's **Apply & Restart** does both in one click. The footer
says so ("Applies to the next read") instead of a live count.

## 5. Where the code lives

| Piece | File |
| --- | --- |
| Scenario table | `src/sandbox/sandbox_scenarios.gd` |
| Scenario setup | `GameManager.prepare_sandbox()` / `restart_sandbox()` |
| Training dummy | `src/sandbox/training_dummy.gd`, `training_dummy.tscn` |
| Dummy placement / readout | `src/sandbox/dummy_field.gd` |
| Balance discovery | `src/sandbox/balance_catalog.gd` |
| Shown / hidden fields, categories, labels, units | `src/sandbox/balance_layout.gd` |
| Balance writes / reset / save | `src/sandbox/balance_tuner.gd` |
| Scenario picker UI | `ui/sandbox/scenario_picker.gd` |
| God-mode panel (Game / Inspect / All values / Log), F2, switches | `game/sandbox/sandbox_panel.gd` |
| Inspect tab: selected entity, its actions, dummy dials | `ui/sandbox/inspect_view.gd` |
| All values tab: file list + search | `ui/sandbox/all_values_view.gd` |
| One file's values: categories, hidden fields, footer | `ui/sandbox/values_pane.gd` |
| One collapsible category of values (number fields, amber = changed) | `ui/sandbox/value_section.gd` |
| Look: palette, Theme, line icons (SVG paths, drawn at runtime), field → icon map | `ui/sandbox/god_mode_style.gd` |
| Collapsible card (chevron, coloured icon, title, badge, summary) | `ui/sandbox/god_mode_fold.gd` |
| Game tab sandbox part (Runner / Hunter, Scenario, Restart, Exit, Start Crystals) | `game/match/sandbox_controls.gd` |
| Panel placement | `game/sandbox/sandbox_layout.tscn` |
| The panel as a scene (the `Sandbox` autoload in `project.godot`) | `game/sandbox/sandbox_panel.tscn` |
| Panel layout to open in the editor: header, tabs, Game cards and buttons, Log, status (wired by `sandbox_panel.gd`; Inspect / All values are built in code) | `game/sandbox/god_mode_panel.tscn` |
| Theme of the panel, with type variations (`GodModeTab`, `GodModeCard`, …), editable in the Inspector | `ui/sandbox/god_mode_theme.tres` |
| Line icons: the SVG files (white strokes; scenes tint them with modulate, `GodModeStyle.icon()` recolours them) and `render_icons.py` with their path data, which writes them. Imported as `DPITexture`, which keeps the SVG source for exported builds | `assets/sprites/icons/god_mode/` |
| Backup: the panel before the restyle (commit 228f8bf), classes suffixed `Prototype` | `game/sandbox/prototype/` |

To use the backup, point the autoload at it: `Sandbox="*res://game/sandbox/prototype/sandbox_panel_prototype.tscn"`
(and back to `sandbox_panel.tscn` for the current one). Both are never active at once.

The god-mode panel is one fixed-height panel with four tabs; layout and dedup rules:
`ui_audio.README.md` §6.

## 6. Tests

```bash
godot --headless --path . res://tests/sandbox/sandbox_scenario_test.tscn
godot --headless --path . res://tests/sandbox/balance_tuner_test.tscn
godot --headless --path . res://tests/sandbox/training_dummy_test.tscn
godot --headless --path . res://tests/sandbox/balance_layout_test.tscn
godot --headless --path . res://tests/sandbox/balance_live_test.tscn
python tools/test/test_sandbox_wiring.py
python tools/test/test_sandbox_left_half.py
```

`balance_tuner_test` edits balance resources in memory and rolls every change back; it asserts
at the end that it left the data exactly as it found it, because a leftover edit could be
written to disk by a careless Save.

## 7. Hotkeys

| Key | Effect |
| --- | --- |
| `G` | Minimize / expand the god-mode panel |
| `F2` | God-mode panel → All values (again: back to the previous tab) |
| `Esc` | Leave All values, or close the scenario picker |

`F2` is free of gameplay bindings (`Q` `W` `E` `R`, `1`–`4`, `A`, `C`, `F`, `G`, `H`, `T`,
`Space`) — keep it that way when adding sandbox hotkeys.
