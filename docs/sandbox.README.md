# Sandbox

Owner of the single-player sandbox: the scenarios behind the lobby's **Sandbox** button, the
training dummies, and the live balance editor. Everything here is a development tool. It must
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
  as a change in F2 and can be saved from there), so there is no second, sandbox-only number. It
  is shown only for scenarios that read the match starting Crystals (Free play, Early game).
- **Restart** resets the current scenario at any time: characters respawn, buildings are
  removed, Crystals go back to the scenario's start value.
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
| Measurement | Records total damage and a rolling DPS over `DPS_WINDOW` (5 s) | The readout in the sandbox Test panel |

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

Dials in the god-mode panel's **Dummies** tab (shown while dummies are on the map): **HP**,
**Invincible** (never goes down — for sustained DPS runs), **Reset dummies**, **Clear DPS**.
They are static, so they survive a sandbox restart.

## 4. Balance editor (F2)

The answer to "I want to try a different tower damage / upgrade cost / Hunter damage without
restarting".

- **Open:** `F2`, or *god-mode panel → Test → Edit values*. `Esc` or `F2` closes it.
- **Left:** every `.tres` under `res://balance/`, grouped by directory. Discovered at runtime,
  not listed by hand — `src/sandbox/balance_catalog.gd` walks the directory and reads each
  resource's `@export` fields through `get_property_list()`. A balance field added to
  `BuildingDef`, `RoleConfig`, `SkillDef`, `ResearchDef` or `ShopItemDef` shows up by itself.
- **Right:** one row per field; a per-level or per-rank table gets one row per entry, labelled
  with the level it drives. An edited field turns amber and has its own **Reset**.
- **Nested resources** (a `StatBlock` inside `hunter.tres` or `tower.tres`) get a sheet of
  their own, so the Hunter's melee damage and the Tower's attack speed are editable.
- `BuildingDef` already hides the fields of other kinds from the Inspector, and that filter
  runs in-game too — so a Crystal Mine sheet shows no tower fields here either. One owner for
  the filter, not two.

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
  `died` a second time and pay the bounty twice.
- **Values cached in a static** — `CombatDamage`'s defense constant — are invalidated.

### Resetting and saving

- **Reset** (per field) and **Reset all** restore the value loaded from disk. The tuner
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
starting Crystals the sandbox panel's **Apply & Restart** does both in one click.

## 5. Where the code lives

| Piece | File |
| --- | --- |
| Scenario table | `src/sandbox/sandbox_scenarios.gd` |
| Scenario setup | `GameManager.prepare_sandbox()` / `restart_sandbox()` |
| Training dummy | `src/sandbox/training_dummy.gd`, `training_dummy.tscn` |
| Dummy placement / readout | `src/sandbox/dummy_field.gd` |
| Balance discovery | `src/sandbox/balance_catalog.gd` |
| Balance writes / reset / save | `src/sandbox/balance_tuner.gd` |
| Balance editor UI | `ui/sandbox/balance_editor.gd` |
| Scenario picker UI | `ui/sandbox/scenario_picker.gd` |
| God-mode panel (tabs), F2, dummy dials | `game/sandbox/sandbox_panel.gd` |
| Sandbox tab content (Runner / Hunter, Scenario, Restart, Exit, Start Crystals) | `game/match/sandbox_controls.gd` |
| Panel placement | `game/sandbox/sandbox_layout.tscn` |

The god-mode panel is one fixed-size panel with tabs (Sandbox, Test, Dummies, Session, Log);
layout and dedup rules: `ui_audio.README.md` §6.

## 6. Tests

```bash
godot --headless --path . res://tests/sandbox/sandbox_scenario_test.tscn
godot --headless --path . res://tests/sandbox/balance_tuner_test.tscn
godot --headless --path . res://tests/sandbox/training_dummy_test.tscn
```

`balance_tuner_test` edits balance resources in memory and rolls every change back; it asserts
at the end that it left the data exactly as it found it, because a leftover edit could be
written to disk by a careless Save.

## 7. Hotkeys

| Key | Effect |
| --- | --- |
| `G` | Minimize / expand the god-mode panel |
| `F2` | Balance editor |
| `Esc` | Close the balance editor or the scenario picker |

`F2` is free of gameplay bindings (`Q` `W` `E` `R`, `1`–`4`, `A`, `C`, `F`, `G`, `H`, `T`,
`Space`) — keep it that way when adding sandbox hotkeys.
