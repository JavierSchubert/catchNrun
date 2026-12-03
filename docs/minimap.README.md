# Minimap

## 1. Overview

The minimap provides a compact representation of the map and the information currently known to the local player's team.

It must respect fog of war and must never reveal live information that the Vision system has not made available.

## 2. Map Representation

The minimap shows a scaled copy of the current match map asset (for example the lava background) so the player can relate world layout to the compact view.

Entity and structure markers are drawn on top of that map image at positions that match their relative world coordinates: a unit at the top-left of the playable map appears at the top-left of the minimap, and so on.

Relevant structures and entities can be represented using configured pixel colors or compact icons.

The exact visual mapping should remain configurable.

Examples may include different representations for:

- Runner structures.
- Hunter-related structures.
- Runners.
- Hunter.
- Neutral / interactive objects.

### 2.1. Unit pixel colors (current milestone)

Until minimap fog lands, living units are always shown on the minimap as small equal-sized pixels. Once it does, only units the Vision system allows (own team always; enemy units only while currently visible) are drawn, see §5. Colors are **viewer-relative** (`Unit.minimap_marker_color`), not identical to selection-circle affinity in every case:

| Viewer | Own unit | Allied Runners | Enemy / Hunter |
| --- | --- | --- | --- |
| Runner | Green | Blue | Hunter = Red |
| Hunter | Green | — | Every Runner = Red |

Own and other units use the same pixel size. Selection circles may still use team affinity colors separately.

### 2.2. Neutral structures (Item Shop)

The central **Item Shop** is neutral and drawn **yellow** (`NEUTRAL_COLOR` in `ui/hud/minimap/minimap_dots.gd`) for every viewer — Hunter and Runners alike — as a footprint rect like other structures. It appears as soon as any part of its footprint has been seen by the viewer's team (`VisionSystem.has_explored_rect`) and then stays for good: the shop never moves, changes or dies, so it has no last-known / ghost state. With fog disabled it is always shown. Test: `tests/vision/vision_test.tscn` (`_test_item_shop_marker_once_seen`).

### 2.1.1. Match elapsed timer

A compact clock tile (`ui/hud/match_timer/`) sits **directly above** the minimap (same width, ~36 px tall). It shows `GameManager.match_elapsed` as `m:ss` (or `h:mm:ss` after an hour), counted from preparation / sandbox start through the active match. Layout is applied at runtime in `game/match/hud.gd`.

### 2.2. Camera frustum

The minimap draws a light outline of the current camera viewport so the player can see where they are looking relative to the map.

Since 2026-12-02 the outline is drawn at **60 %** of the real view (`VIEW_RECT_SCALE` in `minimap_dots.gd`), centred on the camera. At full size it covered about half of the small Volcano map and hid the dots under it. Clicking the minimap still centres the camera on the clicked point. Test: `tests/vision/vision_test` (`_test_minimap_camera_frame`).

### 2.2.1. Hunter Seek reveal

Since WP-43 (2026-12-02) Seek no longer draws direction arrows. While Seek is aimed, **LMB on the minimap** casts it at that spot (RMB cancels). While the reveal runs, **only the casting Hunter** sees a blue ring around the revealed area on the minimap (`_draw_seek_reveal`). Runners inside it appear as normal dots, because the reveal is a vision source on the caster's machine (`VisionSystem`). See `controls.README.md` §1.5, `SeekPresentation`, `SeekOverlay` and `src/skills/seek_skill.gd`.

### 2.3. Minimap clicks

| Input | Result |
| --- | --- |
| Left-click | Recenter the match camera on the corresponding world position (`MatchCamera.center_on`) |
| Right-click | Issue a move command for the selected controllable unit to that world position (blue marker); cancels any shift-click chain |
| Shift/Ctrl + right-click | Append a green chain waypoint at that world position |
| `A` then left-click | Issue an attack-move to that world position (red marker); requires an attacker selected; cancels any chain |
| `A` then Shift/Ctrl + left-click | Append a red attack-move chain waypoint (can mix with later green Shift/Ctrl+RMB points) |

World mapping uses the same `minimap_to_world` / `world_to_minimap` helpers as the unit dots. The minimap uses `MOUSE_FILTER_STOP` so clicks are captured and edge-scroll stays off while hovering it.

### 2.4. Scene / style resources

Layout and frame StyleBox live in:

```text
ui/hud/minimap/minimap.tscn
ui/hud/minimap/minimap_frame_style.tres
```

Instanced by `game/match/hud.tscn`. Runtime only binds map bounds / redraws unit dots.

## 3. Vision States

Minimap information reflects the three vision states defined by the Vision system:

```text
Unexplored
Currently Visible
Previously Seen
```

### Unexplored

Do not display entity information that has never been discovered.

### Currently Visible

Display current information and positions for minimap-relevant entities.

### Previously Seen

Display permitted last-known information without receiving hidden live updates.

Only **structures** have last-known information. Units never do (§5).

The authoritative rules and API live in `vision.README.md`.

## 4. Last-Known Structure Information

Static structures persist on the minimap at their last-known position after leaving vision (`VisionSystem.hidden_last_known_buildings()`). This is the only last-known information the minimap keeps.

```text
Structure becomes visible
-> Create / update minimap representation

Structure leaves vision
-> Keep last-known representation
-> Stop updating hidden state

Area becomes visible again
-> Refresh representation from current world state
```

Example:

```text
Enemy Tower discovered
-> Tower appears on minimap

Tower leaves vision
-> Last-known Tower remains

Tower is destroyed outside vision
-> Minimap still shows the remembered Tower

Tower location becomes visible again
-> Vision detects no Tower
-> Remove Tower from minimap
```

## 5. Moving Units

Moving entities such as Runners and the Hunter only expose information permitted by the Vision system.

```text
Own-team unit
-> Always shown, live position

Enemy unit inside current vision
-> Shown, live position

Enemy unit leaves vision
-> Marker is removed immediately
```

Units have **no last-known ghosts**: there is no frozen marker at the last observed position, and a unit leaving vision must not keep moving live on the opposing team's minimap. Only structures persist (§4).

## 6. Team Separation

Runner and Hunter minimap knowledge is separate.

```text
Runner Minimap
-> Runner Team Vision and Knowledge

Hunter Minimap
-> Hunter Team Vision and Knowledge
```

Runner team members may share minimap knowledge if Runner vision is shared.

## 7. Responsibility Boundary

```text
Vision System
-> Determines what the team currently knows

Minimap
-> Converts known information into minimap presentation
```

The minimap should not perform independent hidden-entity detection.
