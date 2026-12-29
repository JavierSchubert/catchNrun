# Controls

## 1. Input and Commands

The game uses mouse-based unit controls similar to League of Legends.

The same basic control system applies to all player-controlled characters, including Hunters and Runners.

### 1.1. Left Click: Selection

Left-clicking a clickable entity selects that entity.

Clickable entities include:

- Players
- Hunters
- NPCs
- Towers
- Destructible objects
- Walls

#### Selectable vs controllable

Every clickable entity can be selected. Selection alone does not grant control.

Each player is their own control group. Only entities that belong to the local player's group can be controlled (movement, attack commands, and similar orders).

Selecting another player's unit (for example a Runner selecting the Hunter) shows that unit's permitted information and draws a selection circle, but does not allow commanding it. Selecting the local player's own unit again restores control of that unit.

```text
Left Click Entity
    |
    +-- Own control group
    |       -> Select
    |       -> Show stats / selection panel
    |       -> Accept control commands
    |
    +-- Other group / team entity
            -> Select
            -> Show permitted stats / selection panel
            -> Do not accept control commands
```

#### Selection circle

When an entity is selected, a selection circle is drawn under it. The circle radius scales with the entity's size (hitbox / visual footprint).

**Structures** (Wall / Tower / Crystal Mine) use the same hover / selected circle path as units (`Building` exposes `set_selection_hover` / selected refresh via `SelectionCircle`).

Hover and selection use the same circle, with different stroke weight:

| State | Circle |
| --- | --- |
| Hover (cursor over hitbox, not selected) | Thinner selection circle |
| Selected | Thicker selection circle |

If the hovered entity is also selected, only the selected (thicker) circle is shown.

#### Selection circle colors

Circle color depends on ownership and team relative to the local player:

| Relation to local player | Color |
| --- | --- |
| Own control group (local player's entities) | Green |
| Same team (Runner-team entities that are not the local player's) | Blue |
| Hunter | Red |

Own-group green takes priority over the Hunter red when the local player is the Hunter and has selected themselves.

**Own buildings are OWN tier** in `SelectionResolver` (`Building.is_own(local)`), same priority band as the local controllable unit when resolving overlapping or box candidates.

#### Double-click type select (own buildings)

Double-clicking one of the local player's own structures selects every owned structure of the same kind (`BuildingDef.Kind`). All selected buildings show selection circles; the BuildingPanel Upgrade / Destroy actions apply to the whole group. Upgrade with the kind's build key (**W** wall, **T** tower, **C** mine, **H** heal tower; WP-33 — no stat picks). Press **D** to destroy (inline "Are you sure?" — **D** / Enter confirms, **N** / Esc cancels). Single-click selection remains single-entity.

#### Collector drones

Own drones (`economy.README.md` §2.4) are selected with a click; a double click takes all of them, a drag box all in it (unless the own Runner stands in the box: then he may be selected instead). With drones selected, right-click a mineral deposit = dig there, an own Collector Hub = bring the load home, anywhere else = fly there; also on the minimap.

#### Drag-box selection

Holding left mouse button and dragging draws a transparent rectangle selection box. On release, entities whose hitboxes intersect the box become selection candidates. Exactly one entity is chosen from those candidates using the priority rules below.

A short press without meaningful mouse travel remains a normal point-click selection. Dragging past a small movement threshold starts the box.

#### Selection priority (box or overlapping hits)

When more than one clickable entity is a candidate:

1. **Own unit first.** If the local player's controllable unit is among the candidates, select it.
2. **Player characters over NPCs.** Hunter / Runner (and other player figures) outrank NPCs and similar non-player clickables.
3. **Otherwise random.** Among multiple non-owned candidates in the same priority band, pick one at random.

```text
Candidates in box / under cursor
    |
    +-- Own unit present?
    |       -> Select own unit
    |
    +-- Else player figures (Hunter / Runner) present?
    |       -> Pick one at random among them
    |
    +-- Else NPCs / other clickables
            -> Pick one at random among them
```

#### Flow

Conceptually:

```text
Left Click / Drag Select
    |
    +-- Clickable Entity (or box candidates)
    |       -> Resolve priority
    |       -> Select entity
    |       -> Show selection circle (color by ownership / team)
    |       -> Determine entity groups / type
    |       -> Update selection panel
    |       -> Enable control commands only if own group
    |
    +-- Non-clickable World
            -> Clear selection if applicable
```

Examples:

```text
Player
-> Show player information

Hunter
-> Show hunter information

NPC
-> Show NPC information

Tower
-> Show tower information

Destructible Object
-> Show object information
```

The exact information displayed for each entity type is defined by the UI / selection panel system.

### 1.2. Right Click: Context Command

Right click issues a context-sensitive command.

```text
Right Click
    |
    +-- Navigable Ground
    |       -> Movement Command
    |
    +-- Valid Attackable Entity
    |       -> Attack Command
    |
    +-- Own damaged, finished structure (Runner)
    |       -> Repair Command
    |
    +-- Invalid Target
            -> Next moveable position
```

#### Movement Command

Right-clicking navigable ground moves the controlled character toward the clicked world position.

Right Click Ground
-> Determine clicked world position
-> Calculate shortest valid path
-> Move along path

Paths go around structures (WP-19, see §4.1): every Wall / Tower / Crystal Mine footprint and the Item Shop block the path, so a unit walks around a wall instead of sliding along it. A click on a structure (or any target inside a solid cell, such as a repair or melee approach point) walks to the nearest walkable cell. A click inside a closed ring of walls walks to the closest reachable point outside it.

A newly issued movement command replaces the current movement or attack command. Right-click on empty ground always takes priority: it clears the explicit attack target and attack-move, cancels any shift-click chain, and walks to the click. Opportunistic auto-attack must **not** interrupt that plain player move while the path is still active (including when the destination is already inside melee range of an enemy or building).

#### Shift-click move chain

Hold `Shift` or `Ctrl` and right-click the ground (or the minimap) to queue **green** move waypoints. `Ctrl` is the browser-friendly alternative because some browsers bypass their context-menu suppression for Shift+right-click. Press `A`, then hold `Shift` or `Ctrl` and left-click to queue **red** attack-move waypoints (also on the minimap). Green and red legs can be mixed in one chain — for example red attack-move points, then more green Ctrl+RMB points.

Dotted lines and rings use the color of the waypoint they lead into. As the unit reaches a waypoint, that ring and its inbound dotted segment disappear.

**Build sites join the same chain** (Runner, WP-25). The unit has one command queue: a placement click is a build site in that queue (`construction.README.md` §2, walk-to-build). `Shift`/`Ctrl` + placement appends the site after everything already queued, and `Shift`/`Ctrl` + right-click appends a waypoint after a queued site — e.g. build A → waypoint → build B runs in exactly that order. Sites are drawn as **cyan** footprint outlines and disappear when built (or dropped). The dotted path is shown only for a chain: a plain placement shows just the site outline, and the path appears once any `Shift`/`Ctrl` command is added to the queue (it stays until the queue is replaced). A plain placement, plain right-click, attack or repair replaces the whole queue — waypoints and unbuilt sites alike (nothing was paid for them). The unit is never locked by a build order.

While a chain is active, the path has priority over enemies in attack range — the unit keeps walking waypoints and does not stop to auto-attack. Cancel the whole chain with a plain right-click or a plain (non-Shift) `A` + left-click attack-move.

**Chained commands never interrupt the running action.** If the unit is moving to a plain right-click destination, attacking (RMB on an enemy), attack-moving (`A` + click) or repairing, `Shift`/`Ctrl` + right-click (or a Shift placement) is queued *behind* it: a plain move still reaches its destination first (it becomes the head of the chain, so the line runs unit → first click → chained clicks), the attack runs until the target is dead or gone, the attack-move until it arrives, the repair until the structure is full — then the chain continues. `Shift`/`Ctrl` + right-click **on an enemy** (unit or structure) queues an **attack** (red ring); when it is reached it becomes the running attack and the chain continues after the kill. Only a non-chained command interrupts: plain right-click (move / attack / repair), plain `A` + click, or a plain placement — they replace the running action and the whole queue. **Red legs are real attack-moves:** a `Shift`/`Ctrl` + `A` + click waypoint, once it is the active leg, behaves exactly like a plain `A` + click — every enemy in acquisition range on the way is engaged, then the unit carries on to that waypoint and the chain continues. A plain `A` + click that is still running becomes the first red leg when you chain onto it. **Green** legs (`Shift`/`Ctrl` + right-click) never stop for enemies: on a green leg auto-attacks do not pull the unit off the path; only attacks you ordered run. Test: `tests/navigation/chain_attack_test.tscn`.

#### Attack Command

Right-clicking a valid attackable entity (with a selected unit that can attack, currently the Hunter) sets that entity as the current attack target. A red click ring flashes on the entity (move clicks stay blue).

```text
Right Click Attackable Entity
    |
    +-- Target within attack range
    |       -> Stop movement if necessary
    |       -> Attack target
    |
    +-- Target outside attack range
            -> Pathfind toward target
            -> Follow target if it moves
            -> Stop when target enters attack range
            -> Attack target
```

The Hunter can **right-click structures** to attack them explicitly (`Unit._request_attack_building`). Auto-acquire of nearby buildings still applies when combat acquisition is allowed. Attack-move (`A` + left click) can also engage structures the same way once acquired.

Melee vs buildings is **footprint-aware** (`StructureMelee` in `src/combat/structure_melee.gd`): reach and in-range add the structure's selection hit radius, and chase / server attack walk to an **approach point** just outside the footprint (same idea as Runner repair) instead of the solid center. `AttackController.in_attack_range` uses that helper for `Building` targets. Building click picking uses a minimum hit radius of 56 px. Structures flash a red attack ring via `Building.flash_attack_target_circle`. The Hunter bot also considers buildings (`_bot_target`: the nearest it can walk to).

#### Mine Command

A Runner with the Mineral Mining research right-clicks a mineral deposit: they walk there and dig load after load (`economy.README.md` §2.3). Any other command or damage stops it. Without the research the click is a plain move and the deposit's hover text names what is missing.

#### Repair Command

A Runner right-clicking one of their **own** structures that is damaged and past its first construction starts the `repair` skill. A green click ring flashes on the structure.

```text
Right Click Own Damaged Structure (Runner)
    -> Walk into repair reach if necessary
    -> Restore HP at the skill's value_per_second (balance/skills/repair.tres)
    -> Stop on its own at full HP
```

Repair restores HP only, never a wall's shield. Any other command (move, chain waypoint, attack-move) cancels it. Right-clicking a structure that is at full HP, still under its first construction, or owned by someone else is a plain move. Right-clicking an own **built Research Center** that needs no repair opens its research dock (like the shop). The mouse cursor always shows what a right-click will do (sword, wrench, test tube, ...; §6). An enemy under the cursor outranks the structure only for a unit that can attack it — a Runner repairing a wall under attack can click right next to the Hunter.

### 1.3. Attack Move

Pressing `A` followed by a left click issues an attack-move command. The ground click ring is red (same attack color as a right-click attack). Escape or right-click cancels attack-move mode before the click.

`A` **arms for the Runner even when melee damage is 0** (Runners cannot attack units). Hunter attack-move combat is unchanged.

```text
A
-> Left Click Position
-> Attack Move (red ground marker)
```

#### Runner A-click destroy

When a Runner has their controllable unit selected and presses `A`, then left-clicks one of their **own** structures, that issues a voluntary destroy — not combat (`HudMode.can_runner_a_destroy` → `ConstructionManager.request_destroy`). Ground under the cursor (or a foreign / enemy building) stays a normal attack-move. Hunters never take this path; they use combat A-move / RMB attack on buildings.

```text
A + Left Click (Runner, unit selected)
    |
    +-- Own structure under cursor
    |       -> request_destroy (BuildingPanel Destroy is the other entry)
    |
    +-- Else
            -> Attack-move to world position
```

During Hunter (or combat-capable) attack move:

```text
Attack Move
    |
    +-- Valid target detected
    |       -> Acquire target
    |       -> Move into attack range if necessary
    |       -> Attack target
    |
    +-- No target detected
            -> Continue toward attack-move destination
```

After the target is no longer valid, the character continues toward the original attack-move destination unless another valid target is acquired.

### 1.4. Camera Center

`C` is **not** a camera key (since 2026-11-28): it is only the Crystal Mine build / upgrade hotkey (§1.6). Centering on the own unit is `F`.

This always targets the local controllable character, even when another entity is currently selected for viewing. Selection does not change what `F` centers on.

Left-click on the **minimap** also recenters the camera on the corresponding world position (see `minimap.README.md` §2.3).

**Mouse wheel zoom:** wheel up zooms in, wheel down out, 10 % per notch between 0.5× and 1.5×, eased and anchored at the cursor (the world point under the mouse stays under it). Wheel over UI (scroll lists, docks) scrolls the UI instead.

Pressing `F` (physical key) centers on the local player's own unit and is **never** context-sensitive. **Holding** `F` follows the unit: every frame while `F` stays pressed the camera re-centers on it (hard lock), and edge scroll / middle-mouse drag are suspended. Releasing `F` leaves a free camera where it is. `F` does nothing when there is no local living unit (dead / observer), and is ignored while a `LineEdit` / `TextEdit` has focus (WP-20 C).

Eliminations and other roster updates must **not** auto-recenter the camera. A free camera stays where the player left it until `F`, a minimap click, or match start.

### 1.5. Hunter skills (`Q` / `W` / `E` / `R`) and Hunter Seek

While the local Hunter is selected and controllable, `Q` / `W` / `E` / `R` (or a click on the slot in the selection-panel skill bar) cast the skill in that slot (WP-32, `docs/progression_rework.README.md` §3.2). The Hunter picks three basic skills (Seek, Sprint, Breaker, Plunder) for Q / W / E and one ultimate (Frenzy or Phase) for R in the skill picker during the Runner preparation; default Seek / Sprint / Breaker / Frenzy. A skill needs at least rank 1; ranks come from skill points, one per level. While the level-up popup is open, `1` / `2` / `3` / `4` spend a point on Q / W / E / R (or click the card). Not Ctrl + key (chain modifier) and not Alt + key (browser menu). Every cast and every point is checked by the host.

The skill bar (2 × 2 slots) shows per skill: key, rank pips, a dark clockwise cooldown sweep with the seconds left, and the effect time with a coloured frame while the effect runs. An unlearned skill is grey and cannot be clicked.

**Seek (`Q`, aimed, WP-43 2026-12-02):** reveals a small area of the map that the Hunter picks.
- `Q` (or the skill slot) **arms** Seek: a dashed ring of the reveal radius follows the cursor. Nothing is cast yet and no cooldown starts.
- **LMB on the world or on the minimap** casts it at that spot. There is no cast range: any spot on the map works (a click outside the map reveals its edge).
- **RMB** (still moves the unit), **Esc** or `Q` again cancels.
- The area (radius 250 / 275 / 300 / 325 / 350 px by rank) stays revealed for 6–10 s; cooldown 40–24 s. It **ignores cliffs**, so it can scout a plateau top from the lowland (`vision.README.md` §3.1).
- Host-authoritative (`Unit._server_cast_seek`); the reveal is sent **to the caster only** and becomes a temporary vision source on that machine. Runners inside it show up in the world and on the minimap like in normal vision; they leave no ghosts. Runners and other peers never see it.

### 1.5.1. Item Shop (RMB)

Right-clicking the central **Item Shop** opens the shop dock on the left screen edge (Hunter and Runner; WP-41, no dim, the world stays clickable). From afar the unit walks to the shop first and the dock opens on arrival; any other command on the way drops that. A left click on the shop opens it too when the unit stands there. While the shop is selected, right-clicks and hotkeys still go to the own unit.

**Hit area and reach** (2026-12-27): the whole square footprint (192 px plus 12 px margin, `ItemShop.is_hit`) and the whole visible model take the click. In reach = the gap between the edge of the unit's body and the edge of the footprint is at most `ItemShop.CAST_RANGE` (90 px), so every side and every corner works for small and big units alike (`ItemShop.in_reach`). The host checks the same with some slack before it buys or sells.

The dock belongs to the place and closes without a button:

- **RMB in the world** closes it **and** runs the command (move / attack / repair), like walking away from the LoL shop (WP-40). The shop closes in `_input`, before the unit's `_unhandled_input` handles the same click.
- **LMB in the world** (or on another HUD panel) closes it and then selects / clicks as usual.
- **RMB on the dock**, `Esc` or the small `×` close it without a command.
- **Walking out of reach** (`CAST_RANGE` + 24 px) closes it by itself.

LMB on the dock buys / sells: Hunter upgrades on affordable rows (price green / red); rows of the Sell tab, and the six inventory slots of the HUD while the shop is open, sell the last level for its price (`Shift` + click: the whole item). Opening the shop closes the research dock.

### 1.6. Runner build / manage hotkeys

Every action in the BuildingPanel is a `HotkeyActionButton` captioned `[Hotkey] Name` (WP-21), so the key is always printed on the button.

While the local Runner has their unit selected (`UNIT_BUILD`) — build grid (2 columns):

| Key | Button | Action |
| --- | --- | --- |
| `W` | `[W] Wall` | Arm / toggle Wall placement |
| `T` | `[T] Tower` | Arm / toggle Tower placement |
| `C` | `[C] Mine` | Arm / toggle Crystal Mine placement |
| `H` | `[H] Heal Tower` | Arm / toggle Heal Tower placement (WP-24) |
| `R` | `[R] Research` | Arm / toggle **Research Center** placement (WP-27; one per player, like the Crystal Mine) |
| `V` | `[V] Collector` | Arm / toggle **Collector Hub** placement (needs the research Mineral Collectors); with a Collector Hub selected: build a drone |
| `E` | `[E] Extractor` | Arm / toggle **Crystal Extractor** placement (needs the research Crystal Extractors) |
| `1`–`6` | `+32` … `+640` | Pick the Extractor tier and arm it (researched tiers only) |

While an owned structure is selected (`BUILDING_MANAGE`):

| Key | Button | Action |
| --- | --- | --- |
| `W` | `[W] Upgrade` | Upgrade selected Wall(s) (+20 % HP) |
| `T` | `[T] Upgrade` | Upgrade selected Tower(s) (+20 % damage per level, rebalance 2026-12-02) |
| `C` | `[C] Upgrade` | Upgrade selected Crystal Mine(s) |
| `H` | `[H] Upgrade` | Upgrade selected Heal Tower(s) (+20 % heal per level, rebalance 2026-12-02) |
| `R` | `[R] Upgrade` | Upgrade the Research Center (each level opens the next research tier) |
| `E` | `[E] Research` | Research Center selected: open its research dock (`docs/research.README.md`). Selecting the center opens it as well; selecting anything else, `Esc`, RMB on the dock or `×` close it |
| `1` / `2` / `3` / `4` | `[1] Focus` … `[4] Warden` | Tower without a specialization selected: pick Focus / Frost / Wound / Warden (WP-27 U-5; free, once, never switched; each needs its research) |

The upgrade key is the kind's build key; another kind's key does nothing. The Tower / Heal Tower stat picks (`1`–`4` / `1`–`2`) are gone since WP-33; on a Tower, `1`–`4` now pick the specialization (and do nothing until its research is done).
| `D` | `[D] Destroy` | Swap the footer to the inline **"Are you sure?"** row with `[D] Yes` / `[N] No` (so `D`, `D` destroys) |
| `D` / `Enter` (while the question shows) | `[D] Yes` | Confirm: destroy every selected structure. The `D` press that opened the question does not count; `Y` does nothing. |
| `N` / `Esc` | `[N] No` | Cancel the confirmation |

While "Are you sure?" is showing, every other key is swallowed (no other hotkey fires behind the question). A selection change or a HudMode change cancels it. The Runner `A`+LMB destroy (§1.3) stays instant — it is already a deliberate two-step input.

Double-clicking an owned structure selects **all** of the player's buildings of that kind (StarCraft-style type select). Upgrade / Destroy then apply to the whole group.

### 1.6.0. Runner Dodge Roll (`Space`)

Once the Runner's owner has researched **Dodge Roll** (WP-27, `docs/research.README.md`), `Space` (or a click on the Dodge slot in the selection panel's skill slot, where the Hunter has his skill bar) makes the selected Runner dash 150 px in 0.25 s: along his current movement, or toward the cursor while standing still. Cooldown 20 / 16 / 12 s by research level; no invulnerability; Walls and the map edge stop the roll. Host-validated (`Unit.request_dodge` → `_submit_dodge`). Without the research `Space` does nothing.

### 1.6.1. Camera hotkeys

| Key | Action |
| --- | --- |
| `C` | No camera function (Crystal Mine hotkey only, §1.6) |
| `F` | Tap: center on own unit. Hold: follow own unit (edge scroll / MMB drag paused) |
| MMB (hold) | Drag-pan the camera |

### 1.7. Debug panels (`G`)

Only when the debug sandbox panels are enabled: `G` minimizes all of them (action bar, tests, game log), or expands them again when all are minimized. Each panel also has its own Minimize button. See `ui_audio.README.md` §6.

---

## 2. Camera

The camera can move independently from the controlled character.

Implementation: `game/camera/match_camera.gd` (`MatchCamera`).

**3D view (`tasks/3d_conversion.README.md`):** this camera steers the 3D view (`src/world3d/match_view_3d.gd`): its position is the ground point the perspective camera looks at (58° down, never rotated), its zoom the visible width there. Every "where is the mouse in the world?" goes through `WorldView.mouse(self)` (`src/world3d/world_view.gd`), never `get_global_mouse_position()`: it follows the mouse ray to the real ground, ramps and plateaus included. For "what is under the cursor?" use `WorldView.touched(viewport, on_ground)`: the visible body of a unit or structure counts, not only its spot on the ground. Right-clicks and the cursor share `RmbIntent.under_mouse`, which falls back to the ground behind a model when nothing can be done with it.

### 2.1. Edge Scrolling

Moving the mouse cursor to the edges or corners of the screen moves the camera in the corresponding direction.

The edge detection margin is configurable in the `MatchCamera` inspector through `edge_margin` (in **screen** pixels; current default: `48` — nearer the screen edge). Scroll speed is `camera_speed` (world units / s; current default: `1600`).

```text
Top edge          -> Move camera up
Bottom edge       -> Move camera down
Left edge         -> Move camera left
Right edge        -> Move camera right

Top-left corner     -> Move camera up-left
Top-right corner    -> Move camera up-right
Bottom-left corner  -> Move camera down-left
Bottom-right corner -> Move camera down-right
```

The movement vector must be normalized so diagonal movement is not faster than horizontal or vertical movement.

```python
direction = normalized(direction)
movement = direction * camera_speed
```

Camera movement does not affect the controlled character.

Edge scroll is **disabled** while the cursor hovers a blocking UI control (`Viewport.gui_get_hovered_control()` is non-null). That covers the settings dock, minimap, sandbox chrome, and similar overlays so scrolling does not fight the UI. Edge scroll is also paused while middle-mouse drag is active.

### 2.1.1. Middle-mouse drag

Hold the middle mouse button and move the mouse to drag the camera. Release middle mouse to stop. The map follows the cursor (the grabbed ground stays under it, at every zoom, in 2D and 3D).

### 2.1.2. Center / follow own unit (`F`)

An `F` tap snaps the camera onto the local unit (`_snap_to_local_unit`, see §1.4). While `F` is held (`Input.is_physical_key_pressed(KEY_F)`), `MatchCamera._process` re-centers every frame and skips edge scroll; MMB drag motion is ignored. Release, focus moving to a text field, or the local unit dying ends the follow; the camera then stays where it is.

### 2.2. Map bounds and overscroll padding

The camera clamps to `PlateauMap.world_bounds()`, but it is allowed to scroll **past** the map edge so that map corners are never glued to screen corners. Units standing on the map edge stay inset and readable.

| Export | Unit | Current default | Meaning |
| --- | --- | --- | --- |
| `edge_margin` | screen px | `48` | Trigger-zone offset from viewport edge for edge-scroll |
| `camera_speed` | world units / s | `1600` | Edge-scroll velocity |
| `zoom_factor` | multiplier | `1.0` | Applied to `Camera2D.zoom` |
| `bound_padding` | screen px | `360` | How far the map edge sits inside the viewport when fully scrolled (minimum, every side) |
| `ui_clearance` | screen px | `48` | Gap between a HUD panel and the map edge when scrolled fully out past that panel |

`bound_padding` is converted to world space with the current zoom (`pad_world = padding / zoom`) so the **on-screen** inset stays consistent at every zoom level.

```text
half_view  = viewport_size / zoom / 2
pad_world  = bound_padding / zoom
min_center = map_origin + half_view - pad_world
max_center = map_end    - half_view + pad_world
```

In 3D the same rule uses the ground visible at the padding lines (`WorldView.offset`); left and right are measured at the bottom of the screen, where the least ground is visible.

If the view is wider/taller than the map, the camera centers on the map along that axis instead of clamping.

**The HUD never hides the map edge.** Per side, the padding grows to what the visible UI covers there + `ui_clearance`, so every map corner can be scrolled out from under the build menu, the minimap, the selection panel or the sandbox chrome (placing buildings in a corner). `MatchCamera` reads the panels of every visible `CanvasLayer` five times per second (`_hud_rects`): the first Control below the full-screen roots, with its whole rect, if anything in it is visible and catches the mouse. `MatchCamera.ui_insets` turns them into per-side insets:

- A panel on one edge counts there (selection panel: bottom 216).
- A corner panel counts on the side it reaches less far into, because scrolling out sideways past it is shorter (build menu 420 x 600 bottom-right: right 436; minimap: bottom).
- Floating dialogs and full-screen controls count nowhere, and neither do empty panels.

The padding grows at once when a panel opens and eases back (`PAD_SHRINK_SPEED` 1400 px/s) when it closes, so the view never jumps. Purely local (each client's own HUD), no network traffic. Test: `tests/session/lobby_and_selection_test` (`_check_camera_ui_padding`).

### 2.3. Zoom

`zoom_factor` is an exported float on `MatchCamera` (range roughly `0.25`–`8.0`). Changing it updates `Camera2D.zoom` directly. Match scenes should not hard-override zoom unless intentionally testing a different value.

---

## 3. Entity Interaction

Entities may expose different interaction capabilities.

### 3.1. Clickable Entities

Clickable entities can be selected with left click. Selection feedback uses the hover / selected circles described in §1.1. Being clickable does not imply being controllable; control is limited to the local player's own group.

Examples:

- Players
- Hunters
- NPCs
- Towers
- Walls
- Destructible objects
- Buildings

A clickable entity provides information that can be displayed in the selection panel.

### 3.2. Attackable Entities

Attackable entities can be targeted by attacks.

Examples may include:

- Enemy Players
- Enemy Hunters
- Hostile NPCs
- Towers
- Destructible objects
- Walls
- Buildings

Whether an entity is attackable depends on gameplay rules such as:

- Team
- Entity type
- Current state
- Invulnerability
- Destruction state

Clickable and attackable are separate properties.

For example:

```text
Friendly Player
-> Clickable
-> Not Attackable

Enemy Hunter
-> Clickable
-> Attackable

Destructible Wall
-> Clickable
-> Attackable

Non-interactive Environment
-> Not Clickable
-> Not Attackable
```

This distinction should be reflected by Godot groups, components, or other entity capabilities rather than relying on a single entity type.

---

## 4. Movement and Target Acquisition

Units walk in a straight line when it is free and otherwise around cliffs, lava, structures and mineral deposits. **Runners jump up and down cliffs** (2026-12-27); the Hunter needs the ramps.

### 4.1. Pathfinding

`UnitMovement.order_move` asks `NavigationPaths.to_point`, which asks the map's `NavigationMap` (host only, `src/navigation/navigation_map.gd`):

1. **Straight first.** If the body fits along the straight line (cast with the real collision shapes), that is the way.
2. **Else around it.** `AStarGrid2D` on points 16 px apart where this body size can stand, then every corner that can be skipped is left out. So a Runner uses a door the Hunter does not fit through.
3. **Target out of reach** (inside a cliff or a structure, behind closed Walls): the way leads to the nearest point that can be reached, and the order ends there.

**Cliff jumps (Runner):** `RoleConfig.cliff_jump_speed` above 0 (Runner 320 px/s, Hunter 0) makes a unit a climber. `NavigationMap.climbing_way` searches a second grid in which the cliff rims, bands and ramp rails (`ArenaMap.cliff_bodies`) can be crossed (a step counts ×`CLIMB_COST` 1.2); lava, water, props, the border and structures stay in the way, so Walls behind the rim still keep him out. Each crossing becomes one jump from the last free point to the next one. `UnitMovement` flies it in a straight line without collision (at least 0.3 s); it cannot be interrupted, an order given in the air starts at the landing point, and there is no Dodge Roll in the air. No key: a right-click on the plateau is enough.

**Cooldown:** `RoleConfig.cliff_jump_cooldown` (8 s from take-off to take-off; the Hunter gets time to follow). Meanwhile `UnitMovement` compares the way over the cliff, waiting included, with the way over the ramp and takes the faster one; if only a jump leads there, the Runner waits at the cliff. After each landing with another jump ahead it compares again. The skill slot of the selection panel shows the jump and its cooldown, next to the Dodge Roll once that is researched (`ui/hud/runner_dodge_slot.gd`).

 Every peer sees the hop (`Unit.jumped`, `UnitModel`).

The terrain is measured once at the start of the match. Structures and deposits are compared with the grid at every search, so building and destroying needs no notification. A unit that is stopped, for example by a Wall that went up in its way, looks for a new way after 0.25 s and gives up after four tries. A chasing unit looks again when its target has moved 40 px.

When moving toward a fixed position:

```text
Movement Command
-> Calculate path
-> Follow path
-> Reach destination
-> Stop
```

When moving toward an attack target:

```text
Attack Command
-> Track target position
-> Recalculate movement as necessary
-> Enter attack range
-> Stop
-> Attack
```

### 4.2. Acquisition Range

Automatic targeting uses `acquisition_range`.

The nearest valid attackable entity within acquisition_range becomes the current target, unless a target has been explicitly specified by a direct attack command or acquired through an attack-move command.

Target priority is:

1. **Direct Attack Command:** The explicitly clicked attackable target has the highest priority.
2. **Attack Move:** A valid target acquired while executing an attack-move command has the second-highest priority.
3. **Automatic Acquisition:** If no target has been specified or acquired, the nearest valid attackable entity within `acquisition_range` becomes the current target.

Once a target has been acquired, the character should keep that target instead of continuously switching to another, closer target.

The current target is released when:

- The target is defeated or destroyed.
- The target becomes invalid or non-attackable.
- The target leaves the allowed acquisition or chase range.
- The player issues a new command that replaces the current target.

After the current target is released, automatic target acquisition may select the nearest valid attackable entity within `acquisition_range`.

Attack execution uses `attack_range`.

```text
Acquisition Range
-> Determines whether a valid target can be automatically acquired.

Attack Range
-> Determines whether an attack can be initiated.
```

For example:

```text
acquisition_range = 10
attack_range = 2
```

An enemy at distance `7` can be acquired, but the Hunter must move closer before attacking.

### 4.3. Hunter Automatic Targeting

Hunters may automatically acquire valid targets when the current command allows automatic target acquisition.

```text
Enemy enters acquisition range
    |
    -> Validate target
    -> Acquire target
    |
    +-- Outside attack range
    |       -> Move toward target
    |       -> Enter attack range
    |       -> Attack
    |
    +-- Inside attack range
            -> Attack immediately
```

Explicit player commands take priority when the current command does not allow automatic target acquisition.

---

## 5. Combat

### 5.1. Attack Range

`attack_range` determines the maximum distance from which an attack can be initiated.

Attack range and hit detection are separate concepts.

```text
attack_range
-> Can the attack be initiated?

hitbox / hurtbox
-> Does the executed attack hit an entity?
```

Against structures, effective melee reach is `attack_range + structure selection hit radius` (`StructureMelee.reach`); see §1.2.

### 5.2. Floating combat numbers

Local-only world FX (same presentation pattern as `MoveClickMarker`): rising, fading numbers near the entity whose health changed. Implementation: `src/fx/floating_number.gd` (`FloatingNumber.spawn` / `spawn_on`).

| Kind | Color | Typical source |
| --- | --- | --- |
| Normal damage | White | Melee hit (unit or building), tower projectile impact |
| Crit damage | Yellow | Crit melee / crit tower hit |
| Lifesteal | Green (`+N`) | HP gained from lifesteal on the attacker |
| Regen | Green (`+N`) | Health regen tick (batched when gained ≥ 1) |
| Crystal | Cyan / blue (`+N`) | Crystal Mine tick income |

Numbers spawn with a small random offset around the affected entity, rise upward, and fade out. They do not affect sync — host resolves damage; each peer shows local FX.

World health bars (`HealthBar`): **player units always show** the bar; structures and other entities only show it while below full HP (shield strips follow the same rule when a shield exists).

### 5.3. Attack Types

The combat system supports:

- Melee
- Ranged
- Magic

#### Melee

Melee attacks operate at close range.

They may be:

- Single-target
- Splash
- Area-based

```text
Target within melee attack range
-> Start attack
-> Activate attack hitbox
-> Detect valid hurtboxes
-> Apply damage
```

#### Ranged

```text
Ranged attacks are primarily projectile-based.

Target within ranged attack range
-> Start attack
-> Spawn projectile
-> Projectile travels through world
-> Projectile collides with valid hurtbox
-> Apply damage
```

#### Magic

```text
Magic attacks may use:

- Projectiles
- Direct targeted effects
- Area-of-effect attacks

Examples:

Fireball
-> Projectile

Lightning Strike
-> Direct target

Meteor
-> Area of effect

Individual attacks define their exact targeting and hit-resolution behavior.
```

---

## 6. Cursor Feedback

The cursor shows what a **right-click would do right now**. Click and cursor read one decision,
`RmbIntent` (`src/selection/rmb_intent.gd`): `Unit.rmb_intent_at()` for the selected own unit,
`BuildingPanel.rmb_intent_at()` while own Heal Towers or Towers are selected. So the cursor can never
promise an action the click does not do.

| Situation | Cursor | Right-click does |
| --- | --- | --- |
| Ground, HUD, menus, nothing selected, build placement armed | normal arrow | move (or nothing) |
| Hunter over a visible Runner or Runner structure | sword | attack |
| `A` pressed (attack-move armed, Hunter) | the same sword + a crosshair badge (hotspot = sword tip) | next left click attack-moves |
| Tower(s) selected, over a visible Hunter in attack range | sword | the towers in range focus him |
| Tower(s) selected, over a Hunter out of every range | sword, greyed | reset focus (like the ground) |
| Runner over an own damaged, finished structure | wrench | repair |
| Runner over an own structure that needs no repair (full HP / still being built) | wrench, greyed | move |
| Heal Tower(s) selected, over an own structure in heal range | green cross | set heal focus |
| Heal Tower(s) selected, over an own structure out of range, the tower itself, or another player's structure | green cross, greyed | reset focus (like the ground) |
| Unit over the Item Shop | coin pouch | open the shop; from afar walk there first |
| Runner over an own built Research Center (not damaged) | test tube | open its research dock |
| Runner over an own Research Center still under construction | test tube, greyed | move |
| Mineable resource (not in the game yet) | pickaxe | reserved (`RmbIntent.Kind.MINE`) |

Priority (same as the click): shop in reach > enemy the unit can attack (an enemy unit outranks a
structure next to it) > repair > research > shop out of reach > greyed variants > move. `Shift`/`Ctrl` (chain) only
shows the sword or the arrow, because a chained right-click only queues attacks and moves. A
Control that asks for the pointing hand (`CURSOR_POINTING_HAND`) gets the styled hand.

**Art.** `ui/cursors/cursor_art.gd` (`CursorArt`) draws every cursor from SVG at runtime: shapes
on a 32 x 32 grid, a generated 2 px basalt outline and a soft drop shadow, game palette (steel,
gold trim, crystal cyan, violet, heal green). Each cursor has a hotspot on its tip (arrow, sword,
wrench, pickaxe) or its centre (cross, pouch, tube, crosshair). Greyed variants are computed
(desaturated, darker, 85 % alpha).

**Same size.** `CursorArt` measures each drawn shape (outline and shadow included) and scales and
centres it so its longest side is `CursorArt.CONTENT` = **28 px** inside the `CursorArt.SIZE` =
**32 px** image. Every cursor looks equally big and none touches the edge (the sword and wrench
used to be clipped). 32 px is the system default size and safe in every browser (bigger custom
cursors are dropped near the window edge by some browsers).

**Sharp.** Cursors are rendered from the vector source at the screen's pixel size, never scaled
up: 32 px x the pixel ratio (64 px at 200 % scaling / 4K, at most 128 px), re-checked every
second (window moved to another screen, browser zoom). Desktop builds hand the image to
`Input.set_custom_mouse_cursor`. In the browser Godot would write a plain `url(png)` cursor that
the browser scales up (blurry); `CursorManager` instead sets the canvas cursor to
`image-set(url(png) 2x)` (plus a `url()` fallback for old browsers) with a small script
(`WEB_SHIM`), so the browser shows the image made for the screen.

**Own art.** Painted art replaces a cursor without code: put `assets/sprites/cursors/<id>.png`
(transparent, square, ideally 64 or 128 px; ids: `arrow`, `hand`, `sword`, `attack_move`,
`wrench`, `heal`, `shop`, `research`, `pickaxe`).

**Cost / multiplayer.** Purely local: no network traffic, each player only evaluates their own
mouse. The intent is re-evaluated at most every 50 ms or when the mouse moves (a scan over the
units and structures with plain distance checks), and the OS cursor image
(a hardware cursor without lag, also in the web build) is only
swapped when the cursor kind changes. 8 players change nothing for one client.

Tests: `tests/hud/cursor_test.tscn` (images, same size, not clipped, sharp at 2x, web CSS,
hotspots, greyed variant, mapping),
`tests/skills/repair_skill_test.tscn` (Runner / Hunter intents), `tests/shop/item_shop_test.tscn`
(shop), `tests/construction/heal_tower_test.tscn` (heal focus), `tests/combat/tower_projectile_test.tscn`
(Tower attack focus).
The browser test (`web_export_check.py --browser`, README "Browser test") checks the CSS
`image-set ... 2x` cursor in a real browser at pixel ratio 2.

### 6.1. Attack-Move Cursor

```text
Press A
-> Enter attack-move mode
-> Show attack-move cursor

Left Click Position
-> Issue attack-move command
-> Exit attack-move mode
-> Restore context-sensitive cursor

Cancel
-> Exit attack-move mode (e.g. by pressing Escape or right click)
-> Restore context-sensitive cursor
```

---

## 7. Responsibility Summary

The systems should remain separated by responsibility.

```text
Input
-> Detect player input
-> Issue commands

Selection
-> Determine clicked entity
-> Manage selected entity
-> Update selection panel

Targeting
-> Determine valid attack targets
-> Handle target acquisition

Navigation
-> Calculate and follow movement paths

Combat
-> Check attack range
-> Execute attacks
-> Resolve hitboxes and hurtboxes

Cursor
-> Visually communicate available interactions

UI
-> Display information about the selected entity
```
