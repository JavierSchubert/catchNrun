# CatchNRun

## Project Overview

CatchNRun is a 2D top-down asymmetric multiplayer game with two opposing teams:

- **Runner Team**
- **Hunter Team**

## Networking

The game uses Godot's high-level multiplayer API over WebSockets. In Partybox, `runbox` starts a separate CatchNRun server on TCP port **9082**; browser builds connect to it using the hostname of the exported game page. The first registered player is the lobby host and controls session transitions, while the headless server remains authoritative for gameplay. If that player disconnects, the next connected player takes over.

```bash
./buildbox build catchNrun
./runbox run
```

In the browser, enter a name and choose **Connect**. Native desktop builds retain local **Host** and **Join** controls for development and LAN tests. For native development without Docker, `bash games/catchNrun/run-server` starts a local headless server on port 9082; do not run it alongside the managed server.

The development sandbox appears in browser builds for the dedicated-server lobby host. Its Runner and Hunter example buttons add bot clients, and **Skip** ends the Runner preparation early so the Hunter spawns. Only the current lobby host can use these controls, and the normal player limit still applies.

The optional `[network] server_url` project setting overrides the browser-derived `ws://` / `wss://` endpoint. The bundled server is plain WebSocket; HTTPS hosting therefore needs a TLS-terminating proxy for `wss://`. Allow TCP **9082** through the host firewall for LAN access. Stop the managed server before running `scripts/test/smoke_test.ps1`, which starts its own WebSocket host and bot clients on that port.

The Runner Team receives a configurable head start of initially `60 seconds`. During this preparation phase, the Runners must escape, generate Crystals, and construct defenses before the Hunter spawns on the map.

The Runners can build Crystal Mines, Walls, and Towers. Walls are used to block or delay the Hunter, while Towers can attack the Hunter from behind the defensive line. All structures have health and can be attacked and destroyed.

Crystal Mines generate Crystals at a configurable interval, initially every `2 seconds`. A level 1 Crystal Mine generates `1 Crystal` per tick. Upgrading the mine increases its output by powers of two until it reaches `2048 Crystals` per tick.

```text
Level 1  -> 1 Crystal / tick
Level 2  -> 2 Crystals / tick
Level 3  -> 4 Crystals / tick
...
Level 12 -> 2048 Crystals / tick
```

The first upgrade may initially cost `16 Crystals`. Generation intervals, upgrade costs, health values, and other balance parameters must remain configurable for playtesting.

The Hunter earns Crystals based on damage dealt to Runners and their structures. The Hunter also receives a smaller amount of passive Crystal income from the central Hunter Shop so that active combat remains the primary source of progression.

At the Hunter Shop, the Hunter can purchase items and upgrades that modify character stats, including:

- Health
- Health regeneration
- Defense
- Movement speed
- Damage
- Critical chance
- Critical damage
- Lifesteal

The map uses fog of war. Hunter and Runner teams can only see entities within their team's current vision area. The minimap displays discovered structures using configured pixel colors or icons. When a structure leaves vision, its last-known information remains until that location becomes visible again and the information can be refreshed.

## Testing

### While developing a feature: the quick loop

```bat
.\integration_test.cmd -Quick               :: only what your uncommitted change touches
.\integration_test.cmd -Quick -Base main    :: everything the branch changed since main
python tools\build.py --game catchNrun      :: (repo root) once at the end: web export for playtesting
```

`-Quick` runs the import (parse errors), the Python checks (~3 s), and only the test scenes that
can see the change, picked by `tools/test/select_tests.py`: a scene runs when it refers to a
changed file by path, `class_name` or autoload name, directly or through one file that uses it
(never through hubs like `GameManager` or `Unit`). Docs and assets select nothing. The
multiplayer smoke test runs only when network code (`@rpc`, `server/`, bots) changed; the web
export is skipped. `python tools/test/select_tests.py` alone prints what would run and which
changed scripts no test covers.

### Before a merge: the full run

One command runs every automated check and builds the web export:

```bat
integration_test.cmd        :: cmd, or double-click it in Explorer
.\integration_test.cmd      :: PowerShell / VS Code terminal
```

The first time, tell it where the Godot **console** exe is (it is remembered in the gitignored `godot_path.local`):

```bat
.\integration_test.cmd -Godot "C:\Path\To\Godot_v4.7.2-stable_win64_console.exe"
```

It runs, in order: project import, `tools/test/*.py`, every automated `tests/**/*_test.tscn` scene, the multiplayer smoke test (host + 3 bots on port 9082, so stop a running game server first), and the `Web` export to `build/web/` with an HTTP serve check. Exit code `0` means everything passed. The full result list is in `build/test-reports/integration_summary.txt`; `build/test-reports/logs/` keeps logs only for what failed.

Useful options: `-SkipWeb` / `-SkipSmoke` / `-SkipPython` for a quicker run, `-Filter <text>` to run only matching tests (e.g. `-Filter balance`), `-Browser` to also boot the web build in headless Edge/Chrome (see below).

### Browser test

Checks the real web export in a real browser (headless Edge or Chrome, via Playwright). It does not simulate anything.

One-time setup (the Python package only; it uses the installed Edge / Chrome, no browser download):

```bat
pip install playwright
:: if pip reports CERTIFICATE_VERIFY_FAILED (company proxy / virus scanner), use the Windows
:: certificate store instead. It still verifies TLS:
pip install --use-feature=truststore playwright
```

Run it:

```bat
.\integration_test.cmd -Browser                                   :: full run + browser test
python scripts\test\web_export_check.py build\web --browser       :: only the export in build\web
python scripts\test\web_export_check.py build\web --browser --screenshot build\test-reports\web.png
```

It serves the export over HTTP, opens it at 1280 x 720 with **pixel ratio 2** (like a 200 % / 4K screen) and checks:

- the page has a game canvas and the engine boots (`--boot-seconds`, default 25);
- no uncaught JavaScript errors and no Godot script errors in the console;
- the game cursor is sharp: the canvas cursor is CSS `image-set(... 2x)` (`docs/controls.README.md` §6).

On a failure it prints the last 40 console lines. Without Playwright the browser step fails with `Playwright missing`, so it never passes silently.

Test rules that keep the suite fast and quiet:

- Test scenes run with `--fixed-fps 60`: game time advances 1/60 s per frame without waiting for the clock, so a test that waits for units to walk costs CPU time, not real seconds.
- Tests check mechanics, not tuning. Balance numbers are tuned in the sandbox and saved to `balance/*.tres`, so a test reads the expected price, rate or HP from the data (`ShopCatalog.cost_for`, `economy_config.hunter_crystals_per_damage`, `max_health * 0.5`) instead of pinning `1000.0`.
- Design goals that depend on tuning (Mine timeline, early Tower vs Hunter) live in `tests/balance/balance_curve_report.tscn`: a report run by hand that always exits 0, never a gate.
- Interactive scenes that only quit on Esc are named `*_playground.tscn` (e.g. `tests/construction/building_grid_playground.tscn`) and are never part of a run.

## Balance data

Every tunable number lives in `.tres` files under `balance/`, one file per thing, named after it (`balance/buildings/tower.tres`, `balance/units/hunter.tres`, `balance/skills/seek.tres`, `balance/shop/items/shop_move.tres`, ...). Open one in the Godot Inspector to edit it. Buildings have per-level tables (`hp_per_level`, `cost_per_level`; entry 0 is level 1). `tests/balance/balance_data_test` checks that every file loads and each table has one entry per level.

## Documentation

The authoritative instructions for building the game are stored as separate Markdown files under the `docs/` directory.

```text
docs/
├── building.README.md
├── construction.README.md
├── controls.README.md
├── economy.README.md
├── gameplay.README.md
├── maps.README.md
├── minimap.README.md
├── project_architecture.README.md
├── sandbox.README.md
├── selection_panel.README.md
├── stats.README.md
└── ui_audio.README.md
```

Implementation progress vs these docs is tracked in `tasks/checkpoints.README.md` (done) and `tasks/working_packages.README.md` (open).

Each document owns a specific part of the game design and implementation.

| Document | Responsibility |
| --- | --- |
| `building.README.md` | Build grid, footprints, placement validation, physics layers for structures |
| `construction.README.md` | Building placement, Crystal Mines, Walls, Towers, structure health, destruction, and upgrades |
| `controls.README.md` | Selection, movement, attack commands, attack-move behavior, camera controls, and cursor feedback |
| `economy.README.md` | Crystals, Crystal Mine progression, Hunter damage income, passive income, costs, and spending |
| `gameplay.README.md` | High-level game rules, session screens, role selection, teams, match flow, objectives, Runner preparation phase, and win/loss behavior |
| `maps.README.md` | The match maps, choosing one, adding one |
| `minimap.README.md` | Minimap presentation, team knowledge, visible entities, and last-known information |
| `project_architecture.README.md` | Repository structure, technical architecture, Godot conventions, multiplayer, testing, and deployment |
| `sandbox.README.md` | Sandbox scenarios, training dummies, and live balance editing (Inspect / All values, F2) |
| `selection_panel.README.md` | Selected-entity information and contextual actions shown in the bottom HUD |
| `stats.README.md` | Character stats, modifiers, constraints, stat calculation, critical hits, and lifesteal |
| `ui_audio.README.md` | Settings dock, audio buses / playlist, lobby presentation, sandbox chrome layout |

## Documentation Rules

The documentation files are the source of truth for implementing the game.

When building or modifying a feature:

1. Read `gameplay.README.md` to understand the high-level rule or objective.
2. Read `project_architecture.README.md` to understand where the implementation belongs and which architectural principles apply.
3. Read the system-specific document for detailed behavior.
4. Preserve the separation of responsibilities between gameplay, UI, economy, construction, controls, stats, and minimap presentation.
5. Do not implement conflicting rules in different systems.

If the same topic appears in multiple documents, the document that owns the system is authoritative.

Examples:

```text
Session screens and Hunter selection
-> gameplay.README.md

Scene transitions and per-scene tests
-> project_architecture.README.md

Crystal generation and costs
-> economy.README.md

Wall placement and destruction
-> construction.README.md

Left-click selection and right-click commands
-> controls.README.md

Displayed selection information
-> selection_panel.README.md

Stat calculation
-> stats.README.md

Fog-of-war minimap presentation
-> minimap.README.md

Settings dock, music playlist, lobby UX, sandbox chrome layout
-> ui_audio.README.md

Sandbox scenarios, training dummies, live balance editing
-> sandbox.README.md

Camera edge scroll / overscroll padding / UI hover / minimap click
-> controls.README.md §2

Editor-preview HUD shells and StyleBoxes
-> project_architecture.README.md §5.3
```

Gameplay values that are expected to change during balancing must remain configurable and must not be hard-coded into UI components.

## Current runtime configuration (UI / audio / camera)

Snapshot of what is wired today (CP-12). Full detail: `docs/ui_audio.README.md` and `docs/controls.README.md` §2.

### Autoloads

```text
… → SettingsManager → SoundManager → BotClient → Sandbox
```

Settings load `user://settings.cfg`, push volumes onto SoundManager, then call `ensure_music()`.

### Audio

| Piece | Configuration |
| --- | --- |
| Bus layout | `default_bus_layout.tres` → Master → Music / SFX (`project.godot` `[audio]`) |
| Defaults | Music `0.75`, SFX `0.85`, both unmuted |
| Playlist | `osrs_bh1` → `osrs_bh2` → `osrs_bh3` → loop; continues across scene changes |
| Scene rule | Call `SoundManager.ensure_music()` — do not restart music per scene |
| MP3 load | Raw file bytes into `AudioStreamMP3` when Godot imports are invalid |
| Persist | `[audio]` + optional `[video] fullscreen` in `user://settings.cfg` |

### UI

| Piece | Configuration |
| --- | --- |
| Settings gear | Top-right on lobby, role selection, and match (`SettingsMenu.attach`); clear of the build panel; audio overlay opens to the gear's left, top-aligned |
| Lobby | Browser joins the game-owned WebSocket server; desktop retains local Host/Join |
| Match maps | Caldera, Winter Village, Oasis: `src/maps/map_catalog.gd`, `assets/maps/*_map/`; the lobby host picks one (`docs/maps.README.md`) |
| Sandbox | One god-mode panel flush left (x 16, 460 px wide, tabs Game / Inspect / All values / Log, fixed height, `G` minimizes), placed by the hand-editable scene `game/sandbox/sandbox_layout.tscn` (slot GodMode, loaded by `sandbox_layout.gd`); bot headless default **on** |
| Sandbox scenarios | Lobby **Sandbox** opens a scenario picker: Free play / Hunter training ground / Early game (`docs/sandbox.README.md`) |
| Balance values | God-mode **Inspect** (the selected entity) and **All values** (`F2`, every `balance/*.tres`): each value once, in collapsible categories, live on everything on the map; reset per file / all, optionally save back |
| Match HUD status | Top-center (not offset for the sandbox) |

### Camera (`MatchCamera`)

| Export | Default | Notes |
| --- | --- | --- |
| `edge_margin` | `48` | Screen px trigger zone for edge scroll (nearer the edge) |
| `camera_speed` | `1600` | World units / second (edge-scroll velocity) |
| Middle-mouse drag | hold MMB | Pan camera until release |
| `zoom_factor` | `1.0` | Sets `Camera2D.zoom` |
| `bound_padding` | `360` | Screen px overscroll so map corners stay inset; converted with `/ zoom` |
| `ui_clearance` | `48` | Extra overscroll per side beyond the HUD covering it, so the UI never hides the map edge (`controls.README.md` §2.2) |

Also: no edge scroll over blocking UI; no auto-recenter on eliminations; minimap LMB → `center_on`; `C` no longer moves the camera (Crystal Mine hotkey only); `F` tap centers on own unit, `F` hold follows it (edge scroll / MMB drag paused, ignored while typing).

### Match HUD / styles (CP-13)

| Piece | Location |
| --- | --- |
| Match HUD scene | `game/match/hud.tscn` |
| Selection panel / minimap | `ui/hud/selection_panel/`, `ui/hud/minimap/` (+ StyleBox `.tres`) |
| Shared menu styles | `ui/styles/` |
| UI kit gallery | `ui/widgets/ui_kit/ui_kit.tscn` |
| Spawns | Markers of the map `Spawns/Player1…4` / `Spawns/Hunter`; `Match.spawn_ring_radius` only as fallback without a map |

## Implementation Principle

The game should be built as modular, data-driven systems.

```text
Gameplay Rules
-> Define what should happen

System Specifications
-> Define which system owns the behavior

Godot Implementation
-> Implements the behavior using scenes, scripts, components, and resources

UI
-> Presents state and emits player intent without owning gameplay rules
```

Before implementing a feature, use the relevant file under `docs/` as the primary instruction set.
