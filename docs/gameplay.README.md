# Gameplay

## 1. Game Overview

The game is an asymmetric team-based strategy and survival game with two opposing teams:

- **Runner Team**
- **Hunter Team**

Runners receive a preparation head start. During this time they build an economy and defenses before the Hunter enters the map.

The Hunter must break through those defenses and eliminate the Runners.

```text
Runner Team
-> Generate Crystals
-> Build and upgrade defenses
-> Protect territory and survive

Hunter Team
-> Spawn after the head start
-> Hunt and deal damage
-> Earn Crystals
-> Buy stat upgrades
-> Break defenses
-> Eliminate Runners
```

## 2. Session Flow

A session moves through three screens, in order:

```text
s0 Lobby
-> s1 Role Selection
-> s2 Game
```

Players stay connected across the screens. The host is the authority for closing a screen and for the role result. Changing from one screen to the next is done by the scene transition manager described in `project_architecture.README.md`. That manager receives the scene to leave and the scene to open. It does not decide roles or match rules.

Each screen can be opened and tested on its own. A test does not have to play through the earlier screens.

### 2.1. Lobby (s0)

The lobby is the first screen. Players host or join and see who is connected.

The lobby does not assign roles. When the host continues, the session moves to role selection.

**Bots.** The lobby host can add and remove computer players (**Add bot** / **Remove bot**). They count as players, fill the side nobody wants, and one of them is the Hunter when no human asks for it. The host plays them (`GameManager.is_ai`, roster id from `AI_PLAYER_ID`); they need no process or connection of their own, unlike the test bots of `--bot=...`.

**Practice against bots** in the start menu (also in the web build, no server needed) is an offline match against such bots: map, side, number of Runners (1–7) and difficulty (easy: twice the preparation for a Runner, half of it for the bots of a Hunter) — `PracticePicker`, `GameManager.start_practice`. It is a normal match with a normal end. **Wins against bots only do not count for skins.**

| Bot | What it does |
|---|---|
| Runner (`RunnerBot`, rules in `RunnerBotBrain`) | takes a free plateau, builds a Mine, closes the ramp, adds Towers, upgrades stage by stage (Research Center and Heal Tower from stage 3), repairs, and runs to another plateau when the Hunter gets through. It pays and waits like everybody else. No Extractors, drones, research or Dodge Roll yet. |
| Hunter (`HunterBotBrain`, `Unit._hunter_bot_tick`) | goes for the nearest target it can walk to, so for the Walls of a closed base; casts, shops, and heals at the Item Shop below 35 % Health. It knows where the targets are. |

Test: `tests/bots/practice_test.tscn`.

### 2.2. Role Selection (s1)

The selection screen is a vote, split into two sides:

```text
Left side
-> Runners

Right side
-> Hunter
```

Each player chooses a side. The choice is a request. The host resolves the requests when selection closes.
Players also wear a skin for each side: five models, each in a light and a dark version, unlocked by winning (`ui_audio.README.md` §5.1).
A player drawn as Hunter wears the Hunter skin chosen before.

There is exactly one Hunter. Every other player is a Runner.

```text
One player requests Hunter
-> That player becomes the Hunter

Several players request Hunter
-> The host picks one of them at random
-> The others become Runners

Nobody requests Hunter
-> The host picks one connected player at random
```

The same connected players must see the same result. After the host resolves the vote, the session transitions to the game.
The resolved Hunter remains the Hunter when the game starts; every other connected player is assigned to the Runner team.

### 2.3. Game (s2)

The game scene starts only after roles are resolved. Runner preparation, the delayed Hunter spawn, combat, the item shop, and building happen inside this scene.

Those in-game systems are specified by their own documents. Each of them can be tested on its own, without walking through the lobby and the role selection screen first.
Runners and Hunters inherit a shared Unit scene for their stats, health, and health bar. Their movement is clamped to the map bounds. Camera zoom is configurable through `zoom_factor`, currently defaulting to 1.0. The current match uses the Volcano map (`docs/volcano_map.README.md`).

## 3. Teams and Match Flow

### 3.1. Runner Team

Runners can:

- Move and explore.
- Generate Crystals through a Crystal Mine.
- Construct **one Crystal Mine per Runner**.
- Construct Walls and Towers.
- Upgrade Walls to increase their defensive strength and health.
- Upgrade Towers to improve their defensive capabilities.
- Reposition when defenses are breached.

Each Runner may own a maximum of one Crystal Mine at a time. The existing Crystal Mine must be upgraded to increase Crystal generation instead of constructing additional Crystal Mines.

### 3.2. Hunter Team

The Hunter can:

- Move and explore.
- Attack Runners and Runner structures.
- Destroy Walls, Towers, and Crystal Mines.
- Earn Crystals by dealing damage.
- Receive lower passive Crystal income from the central Hunter Shop / base.
- Spend Crystals on items and stat improvements.
- Take damage from Runner Towers.
- Be eliminated if their health reaches zero.

### 3.3. Runner Head Start

The initial preparation duration is configurable.

```text
runner_head_start_duration = 60.0
```

During this period the Runners can establish their economy and defenses. The Hunter has not yet spawned and therefore cannot attack them.

Runners spawn on the Volcano map's `Spawns/Player1…4` markers in the lowland around the central lava spire; more players share them in a small ring so units never stack. The Hunter spawns on `Spawns/Hunter` once the head start ends; the Item Shop stands on `ShopSpot` south of the spire (`match.gd _position_for`, `docs/volcano_map.README.md` §5). Timing is unchanged: Runners appear in preparation; the Hunter only after the head start ends.

When the timer expires:

```text
Runner Head Start Ends
-> Hunter Spawns (center-ring slot)
-> Hunter Gameplay Begins
```

### 3.4. Infection: Catchers

A caught Runner does not watch the rest of the match, he **changes sides** (WP-31, decided 2026-12-29):

```text
Runner is caught (others are still alive)
-> his base falls apart piece by piece, his Crystals, Minerals and research are gone
-> after infection_seconds he is back at the Hunter's spawn as a Catcher
```

- A **Catcher** is a weaker Hunter (`balance/units/catcher.tres`): same skills (recommended set), levels and Item Shop, less Health and damage, and only `catcher_income_share` of the Hunter's Crystals per hit. He sees what the Hunter sees.
- Shot down, he gets up again after `catcher_return_seconds` with his level, skills, items and Crystals.
- **The Runners win when the Hunter himself falls**, no matter how many Catchers there are. The Hunter's side wins when the last Runner is caught; that one does not come back.
- A Catcher wins and loses with the Hunter, but his win does not count for skins: being caught must not pay off. A rematch puts everybody back on the side he started on.
- A base that falls apart pays no bounty, except for pieces the Hunter hit just before (as with demolishing, `economy.README.md` §3.2).
- When the Hunter or the last Runner leaves the session, the other side wins.
- `infection = false` in `balance/rules/match.tres` brings the observers back. The sandbox has no infection.

There is still exactly one Hunter at the start. In the roster a Catcher has `role` HUNTER and `catcher` true; `GameManager.living_hunter_ids` leaves him out, `starting_role` tells where he began. Test: `tests/session/infection_test.tscn`.

## 4. Runner Gameplay Loop

Build Crystal Mine

```text
-> Generate Crystals
-> Upgrade Crystal Mine or Invest in Defenses
-> Build / Upgrade Walls and Towers
-> Delay and Damage the Hunter
-> Generate More Crystals
-> Strengthen Defenses
-> Survive
```

Runners must balance long-term economy against immediate defensive strength.

Each Runner can build a maximum of **one Crystal Mine**. Further investment into Crystal generation is performed by upgrading the existing Crystal Mine.

Initial Runner structures are:

| Structure | Primary Purpose | Upgrade Purpose |
| --- | --- | --- |
| Crystal Mine | Crystal generation | Increase Crystal generation |
| Wall | Path blocking and defense | Increase survivability |
| Tower | Defensive offense | Increase defensive combat strength |

All Runner structures have health and can be attacked and destroyed by the Hunter.

Walls and Towers can be upgraded by their owning Runner using Crystals.

## 5. Hunter Gameplay Loop

```text
Find Runner Defenses
-> Deal Damage
-> Earn Crystals
-> Purchase Upgrades
-> Increase Hunter Power
-> Break Stronger Defenses
-> Reach and Eliminate Runners
```

The Hunter becomes stronger through active combat and purchases made with earned Crystals.

### 5.1. Presentation: swing (WP-11)

`Unit.swung(target, duration)` is emitted on every peer **when the swing starts** (every host melee swing in `Unit._perform_melee`, against Runners and structures alike, whether or not it deals damage). The Hunter's 3D model (`UnitModel`) turns to the target and cuts with the left and the right blade **always in turn** (also with Breaker, whose strike glows orange); a thin arc of light follows the blade. It is never longer than the time to the next strike.

The host emits it locally and broadcasts an unreliable `Unit._rpc_play_swing(target_pos, duration)` so every client sees it (same pattern as floating numbers). It is **cosmetic only**: damage timing and server authority are unchanged, a dropped packet just skips one animation.

## 6. Health and Destruction

Runners, the Hunter, and destructible structures have health.

```text
current_health -= damage
```

When health reaches zero:

```text
current_health <= 0
```

the affected entity is defeated or destroyed:

```text
Runner Health <= 0
-> Runner is eliminated

Hunter Health <= 0
-> Hunter is eliminated

Structure Health <= 0
-> Structure is destroyed
-> Structure functionality is removed
```

Runner Towers can damage the Hunter and therefore contribute directly to eliminating the Hunter.

This means that Runner defenses serve two purposes:

```text
Walls
-> Delay and block the Hunter

Towers
-> Damage and potentially eliminate the Hunter
```

Detailed stat and damage calculations belong to the Stats and Combat systems.

## 7. Vision and Information

The map uses fog of war. Hunter and Runner teams can only observe the world within their available vision.

Information can exist in three states:

```text
Unexplored
Currently Visible
Previously Seen
```

Previously seen information is not updated again until the relevant area or entity becomes visible.

Detailed visibility rules belong to `vision.README.md`.

## 8. Configurable Gameplay Parameters

Values expected to require balancing must be configurable instead of hard-coded into unrelated gameplay or UI logic.

Examples include:

```text
runner_head_start_duration
infection, infection_seconds, catcher_return_seconds
catcher_income_share
crystal_generation_interval
crystal_mine_upgrade_costs
wall_health_per_level
wall_upgrade_costs
tower_health_per_level
tower_upgrade_costs
hunter_crystals_per_damage
hunter_passive_crystal_income
hunter_passive_income_interval
vision_range
```

## 9. System Boundaries

This document defines the high-level game rules. Detailed behavior belongs to dedicated specifications.

```text
Gameplay
├── Session Flow
│   ├── Lobby (s0)
│   ├── Role Selection (s1)
│   └── Game (s2)
├── Teams
├── Match Flow
├── Objectives
├── Runner Gameplay Loop
└── Hunter Gameplay Loop

Stats
├── Character Stats
└── Stat Modifiers

Controls
├── Selection
├── Movement / Attack Commands
├── Camera
└── Cursor Feedback

Economy
├── Crystals
├── Crystal Mine Progression
├── Hunter Damage Income
└── Passive Income

Construction
├── Placement
├── Walls
├── Towers
├── Crystal Mines
└── Structure Upgrades

Vision
├── Team Vision
├── Fog of War
└── Last-Known Information

UI
├── Selection Panel
├── Build UI
├── Hunter Shop
└── Minimap
```