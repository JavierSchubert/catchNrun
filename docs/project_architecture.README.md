# CatchNRun Technical Architecture

## 1. Project Overview

CatchNRun is a top-down asymmetric multiplayer game built with Godot: 2D rules, shown in 3D.

The project consists of three primary modules:

1. **Godot Game**
2. **Test Pipeline**
3. **Build and Deployment Pipeline**

The technical design should prioritize:

- Modular gameplay systems
- Explicit dependencies
- Reusable scenes and components
- Configurable gameplay values
- Multiplayer testability
- Automated builds and exports
- Isolated test and sandbox environments

---

## 2. Technology

The game should use:

- Godot 4.7.2 stable
- GDScript
- Godot's high-level multiplayer API
- A server-authoritative multiplayer model
- Web export for browser-based testing and distribution

The exact approved stable Godot version should be pinned consistently in the repository and CI pipeline.

Before development starts, verify that the intended version is available as a stable Godot release.

---

## 3. Repository Structure

```text
catchNrun/
├── addons/
├── assets/
│   ├── audio/
│   │   ├── music/
│   │   └── sfx/
│   ├── fonts/
│   └── textures/
│
├── autoloads/
│
├── src/
│   ├── components/
│   │   ├── health/
│   │   ├── hitbox/
│   │   ├── hurtbox/
│   │   ├── selectable/
│   │   ├── vision/
│   │   └── targeting/
│   │
│   ├── units/
│   │   ├── hunter/
│   │   ├── runner/
│   │   └── npc/
│   │
│   ├── buildings/
│   │   ├── crystal_mine/
│   │   ├── wall/
│   │   ├── tower/
│   │   └── hunter_shop/
│   │
│   ├── combat/
│   ├── construction/
│   ├── economy/
│   ├── inventory/
│   ├── items/
│   ├── navigation/
│   ├── progression/          # XpProgress curve (WP-14)
│   ├── selection/
│   ├── stats/
│   └── vision/
│
├── game/
│   ├── arena/
│   ├── camera/
│   ├── match/
│   ├── multiplayer/
│   └── sandbox/
│
├── ui/
│   ├── hud/
│   │   ├── health_bar/
│   │   ├── minimap/
│   │   ├── resources/
│   │   ├── selection_panel/          # portrait XP ring + level badge (WP-14)
│   │   └── stats/
│   │
│   ├── menus/
│   ├── overlays/
│   └── widgets/
│
├── tests/
│   ├── integration/
│   ├── multiplayer/
│   ├── scenes/
│   └── bots/
│
├── scripts/
│   ├── build/
│   ├── export/
│   └── test/
│
├── docs/
│   ├── gameplay.README.md
│   ├── controls.README.md
│   ├── stats.README.md
│   ├── economy.README.md
│   ├── construction.README.md
│   ├── building.README.md
│   ├── selection_panel.README.md
│   └── minimap.README.md
│
├── styles/
├── shaders/
├── project.godot
└── README.md
```

---

## 4. Folder Responsibilities

### `addons/`

Contains third-party or custom Godot editor plugins. Gameplay code should not be placed in this directory.

### `assets/`

Contains source assets used by the game, organized by asset type.

### `autoloads/`

Contains globally available Godot services. Possible autoloads include match state, multiplayer session management, configuration access, the scene transition manager, and audio management.

Autoloads should only be used for systems that genuinely require global lifetime or global access. Gameplay entities should not be implemented as autoloads.

### `src/components/`

Contains focused, reusable gameplay capabilities such as Health, Hitbox, Hurtbox, Selection, Vision, and Targeting.

```text
Runner
├── Health Component
├── Hurtbox Component
├── Selectable Component
├── Vision Component
└── Targeting Component
```

### `src/units/`

Contains playable and non-playable units. Each unit folder should keep the primary scene, scripts, and unit-specific resources together.

```text
src/units/hunter/
├── hunter.tscn
├── hunter.gd
├── balance/units/hunter.tres
└── README.md
```

### `src/buildings/`

Contains constructible and interactive structures such as Crystal Mines, Walls, Towers, and the Hunter Shop. Each building's grid footprint defines its rectangular hitbox (`docs/building.README.md`).

### `src/combat/`

Contains attack execution, damage events, projectile handling, melee collision resolution, and area-of-effect resolution. Combat consumes values from the Stats system.

### `src/construction/`

Contains the build grid, placement previews, footprint validation against blocker layers, construction transactions, structure creation, and navigation updates.

### `src/economy/`

Contains Runner Crystal income, Hunter damage-based income, passive income, upgrade costs, and resource transactions.

### `src/navigation/`

Contains movement commands, path creation, path following, and moving-target pursuit.

- `movement.gd` (`UnitMovement`): the order / direct-intent mover.
- `navigation_paths.gd` (`NavigationPaths.to_point`): the single path entry point. Without a map it is the straight line.
- `navigation_map.gd` (`NavigationMap`): ways around terrain and structures, one node per map, host only (`controls.README.md` §4.1).
- `path_follow.gd` (`PathFollow`): walks the waypoints (`ARRIVE_DISTANCE` 12 px).

### `src/selection/`

Contains entity selection and selection-state management. It determines what is selected but does not implement the Selection Panel UI.

### `src/progression/`

Shared XP / level curve helpers (`XpProgress`). Unit state lives on `Unit`; the selection panel draws the portrait XP ring.

### `src/stats/`

Contains stat definitions, modifiers, constraints, and final-value calculation.

### `src/world3d/`

The 3D view of a match, presentation only (`tasks/3d_conversion.README.md`): `MatchView3D` (map, light, camera; the 2D world lies on the ground as a picture), `WorldView` (the only place that converts screen <-> world, 2D and 3D), `GroundHeight`, `ModelView` (one model with tiers and animations), `EntityModels` (one `UnitModel` / `StructureModel` per unit, structure, shop and last-known structure; they only read the 2D nodes; also Tower shots `ShotModel`, `EnergyBeam` for everything made of light between two places: the shots, the Runner's build beam and the Heal Tower's plasma, green to orange with its level; skill effects `UnitEffects`, damage numbers and the placement preview). Servers, bots and headless runs never load it.

### `src/vision/`

Contains vision range, team vision, fog-of-war state, explored areas, and last-known entity information.

### `game/`

Contains the scenes and coordinators that assemble gameplay systems into an actual match.

### `ui/`

Contains presentation logic. UI may display state and emit user intent, but it does not own gameplay rules.

```text
Selection Panel
-> Displays Crystal Mine upgrade cost

Economy System
-> Owns and validates Crystal Mine upgrade cost
```

### `tests/`

Contains integration scenes, multiplayer tests, automated test fixtures, and bot clients.

### `scripts/`

Contains shell scripts and automation used outside the game runtime, including test launchers and export scripts.

### `docs/`

Contains authoritative game and system specifications for developers and AI coding agents.

---

## 5. Architectural Principles

### 5.1. Keep Scenes and Scripts Together

A scene and its primary script should normally be stored in the same feature directory.

```text
wall/
├── wall.tscn
├── wall.gd
├── wall_config.tres
└── README.md
```

Small entity-specific assets may also be stored there. Reusable assets remain under `assets/`.

### 5.2. Connect Signals Explicitly in Code

Signals should be connected explicitly in code instead of relying on hidden editor connections.

```gdscript
func _ready() -> void:
    health_component.health_changed.connect(_on_health_changed)
    health_component.died.connect(_on_died)
```

Signal emitters should not directly update unrelated UI components.

```text
Health Component
-> Emits health_changed

Unit / Presenter
-> Receives health_changed

HUD
-> Updates displayed health
```

### 5.3. Configure Runtime UI Through Code and Data

**Runtime remains the source of truth** for gameplay binding (selected entities, health, Crystals, costs, button states, roster rows, tooltip content). Scripts and resources own that behavior.

**Editor-previewable scenes** hold layout, anchors, StyleBoxes, and visual defaults so designers can open a `.tscn`, tweak margins / styles, and see the HUD without empty pictures:

```text
game/match/hud.tscn
ui/hud/selection_panel/selection_panel.tscn
ui/hud/minimap/minimap.tscn
ui/hud/building_panel/building_panel.tscn   # ~300×360; HudMode UNIT_BUILD / BUILDING_MANAGE
ui/hud/widgets/stat_icon_row.tscn           # shared icon+label row
ui/hud/resource_bar/                        # top-center Crystal HUD
ui/lobby/lobby.tscn
ui/role_selection/role_selection.tscn
ui/styles/*.tres
ui/widgets/ui_kit/ui_kit.tscn   # optional gallery (may instance building panel)
src/hud/hud_mode.gd             # selection → HUD mode rules (shared)
```

Dynamic lists (player rows, action buttons created at runtime) stay code-built on top of the scene shell.

### 5.4. Keep Gameplay Logic Out of UI

UI components may display state, emit user intent, and request gameplay actions.

UI components should not calculate income, apply damage, validate building placement, modify stats directly, or determine fog-of-war visibility.

```text
Upgrade Button Pressed
-> Emit upgrade request
-> Economy / Construction system validates request
-> Upgrade is applied
-> Entity state changes
-> Selection Panel refreshes
```

### 5.5. Prefer Composition Over Deep Inheritance

```text
Runner
├── Health
├── Stats
├── Movement
├── Selection
├── Vision
└── Construction

Hunter
├── Health
├── Stats
├── Movement
├── Selection
├── Vision
├── Inventory
└── Combat

Wall
├── Health
├── Hurtbox
├── Selection
└── Navigation Obstacle
```

### 5.6. Use Data-Driven Configuration

Balance values should be stored as configurable resources rather than scattered across scripts and scenes.

```text
runner_head_start_duration
crystal_generation_interval
hunter_crystals_per_damage
wall_health_per_level
tower_damage_per_level
vision_range
```

### 5.7. Separate Authoritative State From Presentation

Authoritative gameplay state must exist independently of UI components.

```text
Gameplay State
-> Exists independently

UI
-> Observes and displays gameplay state
```

---

## 6. Godot Game Application

### 6.1. Game Type

CatchNRun is a top-down, asymmetric, team-based multiplayer game with Runner and Hunter teams.

### 6.2. Session Scenes

The session is three separate scenes. Who may leave a scene, and how roles are resolved, is defined in `gameplay.README.md`.

```text
s0  Lobby            ui/lobby/lobby.tscn
s1  Role Selection   ui/role_selection/role_selection.tscn
s2  Game             game/match/match.tscn
```

```text
s0 Lobby
-> s1 Role Selection
-> s2 Game
```

The game scene assembles the match. It does not implement every gameplay rule itself.

```text
Game
├── Match
├── VolcanoMap     (assets/maps/volcano_map/volcano_map.tscn at PlateauMap.MAP_ORIGIN — art, obstacles, plateaus, ramps + gates, spawn / shop markers; docs/volcano_map.README.md)
├── Camera
├── HUD            (hud.tscn — status, resource bar, minimap, selection panel, building panel)
└── Debug Tools
```

Players spawn on the map's `Spawns/*` markers (`VolcanoMap.runner_spawn_positions` / `hunter_spawn_position`); the ring around map center (`PlateauMap.spawn_ring_positions`, `Match.spawn_ring_radius`) is only the fallback without a map.

### 6.3. Scene Transition Manager

`SceneTransitionManager` is an autoload. It is the only code that changes the current session scene.

The caller passes both scenes:

```text
transition(from, to)

from
-> The scene the players are leaving

to
-> The scene the players are opening
```

```text
Lobby continues
-> transition(lobby, role_selection)

Role selection is resolved
-> transition(role_selection, game)
```

The manager checks that `from` is the scene currently open, then opens `to` on every connected peer. It does not assign roles, start the preparation timer, or apply gameplay rules.

A scene may also be opened directly, with no previous scene, so it can be tested on its own. In that case `from` is empty.

### 6.4. Match System

Inside the game scene, match states include:

```text
Runner Preparation
-> Hunter Active
-> Match Finished
```

The match system owns the Runner head-start timer, Hunter spawn, elimination, and win/loss conditions. Role resolution happens on the role selection screen before the transition into this scene.

### 6.5. Scene Organization

Gameplay entities should have independently testable scenes where practical.

```text
lobby.tscn
role_selection.tscn
game / match.tscn
hunter.tscn
runner.tscn
wall.tscn
tower.tscn
crystal_mine.tscn
hunter_shop.tscn
arena.tscn
```

---

## 7. Multiplayer Architecture

### 7.1. Networking Model

Use Godot's high-level multiplayer API over `WebSocketMultiplayerPeer`. The game-owned Godot server listens on TCP port `9082`; `runbox` discovers and manages it from `games/catchNrun/server/compose.yaml`. Browser clients derive `ws://` or `wss://` from the exported page hostname, while native clients can connect to an entered address. Native desktop builds can also start a local server for development.

The WebSocket server has peer ID 1 and is not shown as a player. The first registered player becomes the lobby host and controls lobby/role-selection actions; if they disconnect, the lowest remaining player ID takes over. The game server remains authoritative for gameplay and validates client requests. There is no public matchmaking or authentication.

### 7.2. Server Authority

The dedicated WebSocket server validates movement, attacks, damage, Crystal transactions, construction, upgrades, purchases, and match-state changes. The lobby host is a player-level permission, not the network server.

Clients send intent rather than directly assigning authoritative state.

```text
Client
-> Requests Wall Construction

Server
-> Validates position
-> Validates Crystal balance
-> Deducts Crystals
-> Creates Wall
-> Synchronizes result
```

### 7.3. Local Multiplayer Test

```text
Game server
-> Starts the authoritative WebSocket session

Client 1
-> Connects and becomes lobby host

Client 2
-> Connects to the same WebSocket session

Bot Client
-> Connects through localhost
```

### 7.4. Initial Scope Exclusions

The initial implementation does not require public matchmaking, accounts, ranked play, persistent online profiles, or a complex lobby browser. The game-owned server is self-hosted; the browser export does not host a server itself. The bundled server is plain WebSocket, so HTTPS deployments need external TLS termination for `wss://`.

---

## 8. Sandbox and Test Scenes

### 8.1. Development Sandbox

A sandbox or god-mode scene should allow developers to:

- Select Hunter or Runner
- Spawn units and structures
- Modify Crystals and stats
- Apply damage and healing
- Change structure levels
- Start or skip the preparation timer
- Toggle fog of war
- Reveal the map
- Test vision ranges
- Destroy selected entities
- Switch multiplayer roles where practical

The sandbox must not be available in production builds unless explicitly enabled.

### 8.2. Component Test Scenes

```text
health_component_test.tscn
hitbox_hurtbox_test.tscn
stats_test.tscn
selection_test.tscn
vision_test.tscn
construction_test.tscn
```

### 8.3. Multiplayer Test Scene

The multiplayer test scene should support creating a host, connecting local clients, assigning roles, spawning synchronized players, moving, attacking, building, and synchronizing health/resources.

### 8.4. Independent Scene Tests

Every session screen can be run and tested without playing through the screens before it.

```text
Lobby
-> Host, join, show the connected players, and continue

Role Selection
-> Show Runners on the left and the Hunter on the right
-> Accept a side from each player
-> Resolve several Hunter requests by random choice
-> Continue to the game

Game
-> Start from roles supplied by the test
-> Run preparation, the delayed Hunter spawn, and movement
```

Systems inside the game have their own test scenes as well. A test scene supplies only the state that system needs. It does not open the lobby or the role selection screen first.

```text
combat_test.tscn
item_shop_test.tscn
building_test.tscn
```

The same rule applies to the other gameplay systems: each one can be exercised on its own before it is wired into the full session.

---

## 9. Bot Clients

Bot clients provide repeatable multiplayer tests and initially require only simple deterministic behavior.

Capabilities may include:

- Connect to host
- Join match
- Accept assigned role
- Move to configured positions
- Attack configured targets
- Build configured structures
- Remain connected for a defined duration
- Disconnect cleanly

Bots help validate simultaneous connections, synchronization, RPC behavior, spawning, replication, disconnect handling, and basic server performance.

### 9.1. Hunter bot behaviour (WP-32)

The Hunter bot (`--bot=hunter`) plays the Hunter systems, so bot games and the smoke test exercise them. The decisions live in `src/units/bot/hunter_bot_brain.gd` (`HunterBotBrain`, pure and unit-tested in `tests/bots/hunter_bot_brain_test`); `Unit._hunter_bot_tick` carries them out through the **public request paths only** (`request_skill_rank_up`, `request_skill`, `request_shop_buy`, move / attack RPCs). A bot is usually a client peer, so the host validates every request exactly as for a player.

- **Pacing:** one decision every 0.4 s, which also covers the replication delay of a client bot.
- **Skill points:** the ultimate as soon as it opens, then Breaker → Plunder → Sprint → Seek (skills not in the loadout are skipped), then any slot that can still take a point. Slot-based through `skill_loadout`, so every valid loadout works; the bot keeps the default loadout.
- **Casting:** Phase when Health is below 30 % and it took damage in the last 1.5 s (then it runs away from its target while phased); Seek when no Runner is the target (aimed at the plateaus in turn, `Unit._bot_seek_target`, without peeking at Runner positions); Breaker, then Frenzy on a target in range; Plunder while hitting a structure; Sprint on a chase of 450 px or more.
- **Shop:** when the cheapest next item level (`ShopCatalog.cost_for` / `is_max_level`, never hard-coded prices) is affordable and it is not fighting (no damage taken recently, no Runner within 400 px), it walks to the central Item Shop, buys one level every 0.5 s while it can afford one, and returns to hunting. A trip ends on damage or after 25 s; the next one waits 45 s.
- **Smoke test:** `scripts/test/smoke_test.ps1` requires the host log line `[SKILL] … raised … to rank` (the Hunter bot spent its level-1 point over the network); casts are reported but not required (they need a target in range within the short bot lifetime).

---

## 10. Test Pipeline

### 10.1. Project Validation

Validate that the project loads, scripts parse, required scenes import, expected autoloads exist, and configuration files are present.

### 10.2. Automated Tests

Critical tests include:

- Stat calculations
- Damage and health
- Crystal generation and spending
- Construction validation
- Structure upgrades
- Hunter damage-based income
- Match-state transitions
- Visibility-state transitions

### 10.3. Multiplayer Integration Tests

Start one host, one or more clients, and optional bot clients.

Verify connections, spawns, roles, server command handling, authoritative synchronization, consistent client outcomes, and clean disconnect behavior.

Use explicit timeouts so a failed process cannot block the pipeline indefinitely.

---

## 11. Build and Deployment Pipeline

### 11.1. Export Script

A Bash script should generate exports automatically.

```text
scripts/export/export.sh
```

The script should verify Godot availability, import the project if needed, run required tests, create exports, write to a predictable output directory, and return a non-zero exit code on failure.

### 11.2. Web Export

The game should support a browser-compatible Godot Web export.

```text
build/
└── web/
    ├── index.html
    ├── game.js
    ├── game.wasm
    └── game.pck
```

Exact filenames depend on the Godot export configuration. Store the Web export preset in `export_presets.cfg`.

### 11.3. Build Artifacts

Generated exports should normally be published as pipeline artifacts rather than committed to source control.

Artifacts may include the Web build, test reports, multiplayer logs, and import/export logs.

### 11.4. Pipeline Order

```text
Checkout Repository
-> Verify Godot Version
-> Import Project
-> Validate Scripts and Scenes
-> Run Automated Tests
-> Run Multiplayer Integration Tests
-> Generate Web Export
-> Publish Build Artifacts
```

---

## 12. Documentation Rules

Each major system should have one authoritative specification.

```text
docs/
├── gameplay.README.md
├── controls.README.md
├── stats.README.md
├── economy.README.md
├── construction.README.md
├── building.README.md
├── vision.README.md
├── selection_panel.README.md
└── minimap.README.md
```

Each specification should define responsibilities, rules, inputs, outputs, configurable parameters, interactions, and important edge cases.

Avoid defining the same rule differently in multiple files. Reference the authoritative specification instead of duplicating complete definitions.
