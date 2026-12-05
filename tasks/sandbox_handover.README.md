# Handover — Advanced sandbox (state 2026-12-03)

Read this first when continuing the sandbox work. Requirements and design live in
`docs/sandbox.README.md`; this file only records what was built, what was verified, and what
the next person has to do.

## 1. What was asked for, and where it is

| Request | Where it lives | State |
| --- | --- | --- |
| Several scenarios behind the existing Sandbox button | `src/sandbox/sandbox_scenarios.gd`, picker `ui/sandbox/scenario_picker.gd` | code complete |
| Scenario: play the Hunter against a damageable dummy | `src/sandbox/training_dummy.gd` + `.tscn`, `src/sandbox/dummy_field.gd` | code complete |
| Scenario: test the early game | `SandboxScenarios.EARLY_GAME` | code complete |
| Manipulate all the stats behind the UIs (upgrade costs, tower damage, Hunter damage, …) | `src/sandbox/balance_catalog.gd`, `balance_tuner.gd`, `ui/sandbox/balance_editor.gd` (hotkey **F2**) | code complete |

Entry points: lobby **Sandbox** button opens the scenario cards; in the match the sandbox
chrome has a **Scenario** button; `F2` opens the balance editor; the Test panel has the dummy
dials. Command line: `--scene=sandbox --sandbox-scenario=hunter_dummy`.

## 2. Verification status — read this before trusting anything

**Godot was never run.** It is not installed on this machine and the user ruled out installing
it. So: no project import, no parse check, no test scene executed, no UI ever rendered.

What *was* executed, and passes:

```
tools/test/*.py                     19/19 files pass
  test_gdscript_structure.py        160 .gd files structurally sound
  test_sandbox_wiring.py            290 checks
```

Those two files are new. What they actually prove:

- **`test_gdscript_structure.py`** — brackets, strings, indentation and `func …:` across every
  `.gd` file. It was calibrated against the 147 pre-existing files (all of which Godot parses
  today): the first version flagged 92 of them, which proved the checker wrong, not the code;
  after fixing it, 0 findings. Then five syntax errors were injected into a sandbox file and
  all five were caught. So it is both calibrated and has teeth.
- **`test_sandbox_wiring.py`** — every `SandboxX.member` reference in the repo resolves, every
  private `_helper()` call is declared, every `res://` path exists, the `TrainingDummy`
  overrides match `Building`'s signatures, the scenario table is complete, the dummy scene
  keeps its script override. Verified to have teeth by injecting a typo.

What neither can prove, and what therefore remains **unverified**:

1. GDScript type inference and static typing (Variant assignments, typed arrays).
2. Whether the UI actually lays out and is usable — the balance editor and the scenario picker
   have never been drawn.
3. Runtime behaviour of the match: do dummies really get placed on the volcano map, does the
   Hunter acquire them, does an edited value visibly change the game.

One risk is named explicitly in `docs/sandbox.README.md` §3: `training_dummy.tscn` inherits
`building.tscn` *and replaces the root script*, which no other scene in this project does. If
that pattern misbehaves, `SandboxDummyField.populate()` now pushes a clear error rather than
silently placing ordinary Walls.

A risk that was *resolved*: `const DEFS` holding `RoleConfig.Role.RUNNER` — precedent found in
`ui/hud/selection_panel/selection_panel.gd:11`, which does the same and ships.

## 3. The next step

```bat
.\integration_test.cmd -Godot "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
```

Start with import + the new scenes only, it is faster:

```bat
.\integration_test.cmd -Godot "<godot>" -SkipSmoke -SkipWeb -Filter sandbox
```

Three new test scenes are ready and have never run:

- `tests/sandbox/sandbox_scenario_test.tscn` — the scenario table and what
  `prepare_sandbox()` makes of it.
- `tests/sandbox/balance_tuner_test.tscn` — that an edit reaches gameplay (it asserts the
  resource-cache identity the whole editor rests on), plus reset/restore. It rolls every change
  back and checks at the end that it did.
- `tests/sandbox/training_dummy_test.tscn` — instant build, damage recording, down-and-back,
  invincible, DPS window, no bounty.

If the import fails, the likely suspects are in the order listed in §2.

After it is green, the honest remaining work is a **manual pass**: open the sandbox, try each
of the three scenarios, open `F2`, change a tower damage and a wall upgrade cost and confirm
you can see it in the game. None of that has been done.

## 4. Changes to existing files

| File | Change |
| --- | --- |
| `autoloads/game_manager.gd` | `sandbox_scenario`, `prepare_sandbox(scenario_id)`, `restart_sandbox(scenario_id)` |
| `autoloads/launch_options.gd` | `--sandbox-scenario=ID` |
| `autoloads/scene_transition_manager.gd` | passes the scenario to `--scene=sandbox` |
| `game/match/match.gd` | `_spawn_training_dummies()` after the item shop |
| `game/match/sandbox_controls.gd` | Scenario button + current-scenario label |
| `game/sandbox/sandbox_panel.gd` | F2, balance buttons, dummy dials, DPS readout |
| `game/match/hud.gd` | status line mentions F2 |
| `ui/lobby/lobby.gd` | Sandbox button opens the picker |
| `src/buildings/building.gd` | `debug_refresh_from_def()` |
| `src/units/unit/unit.gd` | `debug_refresh_from_config()` |
| `src/combat/damage.gd` | `invalidate_cache()` |

Two real bugs were found and fixed while reviewing the re-seeding: reviving a fallen structure
or character would have fired `died` a second time — for a structure that meant paying the
Hunter his bounty twice. Both now skip anything that is not alive.

## 5. Open design questions for the user

- Dummy defaults are a guess: 5000 HP, 2 s reset, 3 dummies, 5 s DPS window. Nothing has been
  played against them.
- `early_game` currently puts you on the Runner. Should it instead drop you on the Hunter once
  preparation ends, or is switching with the Runner/Hunter buttons enough?
- Should **Save to .tres** exist at all, or is a sandbox-only edit the safer product? It is
  wired and guarded, but it rewrites balance files through Godot's serializer, which drops
  properties equal to their script default (known: `tower.tres` loses `tower_damage_growth`).
