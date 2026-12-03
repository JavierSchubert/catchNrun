# UI, Settings, and Audio

Owns lobby presentation, the persistent settings dock, audio buses / playlist behavior, and the debug sandbox chrome.

---

## 1. Autoloads

| Autoload | Script | Role |
| --- | --- | --- |
| `SettingsManager` | `autoloads/settings_manager.gd` | Loads / saves `user://settings.cfg`; syncs Music/SFX volume + mute onto `SoundManager`; optional fullscreen |
| `SoundManager` | `autoloads/sound_manager.gd` | SFX pool + music playlist; applies bus volumes; starts music at boot |

Load order in `project.godot`: `SettingsManager` before `SoundManager`. Settings re-applies bus values deferred, then calls `ensure_music()`.

---

## 2. Audio buses

Layout file: `default_bus_layout.tres` (wired via `project.godot` → `[audio] buses/default_bus_layout`).

```text
Master
 ├── Music
 └── SFX
```

Defaults on first run (linear 0–1):

| Bus | Default volume | Default muted |
| --- | --- | --- |
| Music | `0.75` | `false` |
| SFX | `0.85` | `false` |

Persisted keys in `user://settings.cfg`:

```text
[audio]
music_volume
sfx_volume
music_muted
sfx_muted

[video]
fullscreen
```

Zero volumes from a broken first save are ignored on load so music does not stay silent.

---

## 3. SoundManager behavior

### 3.1. Loading

- **MP3** streams are loaded from raw file bytes (`AudioStreamMP3.data`) so playback works even when `.import` files are invalid.
- Other formats use `ResourceLoader` when available.

### 3.2. Playlist (persistent across scenes)

Playlist order:

```text
osrs_bh1.mp3 -> osrs_bh2.mp3 -> osrs_bh3.mp3 -> (loop)
```

| API | Behavior |
| --- | --- |
| `ensure_music()` | Starts the playlist only if nothing is playing. Safe to call from every scene. |
| `play_music(type, restart=false)` | Switches only when `type` differs from the current track (or `restart` is true). |
| Track `finished` | Advances to the next playlist entry automatically. |

Scenes should call `SoundManager.ensure_music()` (or rely on boot). Do **not** call `play_music` with a different track per scene unless an intentional theme change is required.

### 3.3. SFX

| Enum | Asset | Typical use |
| --- | --- | --- |
| `UI` | `assets/audio/sfx/UI Pop.mp3` | Animated buttons / UI clicks |
| `ENEMY_HIT` | `assets/audio/sfx/EnemyHit.wav` | Combat |
| `COIN_DROP` | `assets/audio/sfx/coin_drop.mp3` | Economy feedback (reserved) |

UI clicks: `SoundManager.play_ui()` (also wired from `AnimatedButton` when `play_click_sound` is true).

World combat / economy feedback numbers (white / yellow / green / cyan crystal rise-and-fade) are local FX in `src/fx/floating_number.gd`, not audio — see `controls.README.md` §5.2.

---

## 4. Settings dock (every scene)

Scene: `ui/widgets/settings_menu/settings_menu.tscn`  
Helper: `SettingsMenu.attach(parent)`

Layout:

- Gear button (`AnimatedButton` 64px) docks **top-right**: offsets L −88 / T 12 / R −16 / B 92, exposed as `SettingsMenu.DOCK_OFFSET_*` constants. It stays clear of the bottom-right build/manage panel.
- **Reserved gear area (WP-20 A):** `SettingsMenu.DOCK_RESERVED_RIGHT` = `DOCK_OFFSET_LEFT − DOCK_GAP` = −(88 + 12) = **−100**. Reserved for any top-right chrome placed left of the gear. Since 2026-11-28 all sandbox / god-mode chrome lives in the **left** half (§6), so nothing of it is near the gear or its audio overlay.
- Opens an audio overlay with Music + SFX rows (`audio_control_v2`), mute icons from `assets/sprites/buttons/sound.png` atlases. **The overlay opens to the LEFT of the gear (WP-20 B):** `x = gear.x − overlay.width − 8`, `y = gear.y` (top-aligned with the gear), then clamped into the screen with a 16 px margin (`SettingsMenu._place_overlay`). A left click outside overlay and gear closes it (unchanged).

Attached from:

- Lobby (`ui/lobby/lobby.gd`)
- Role selection (`ui/role_selection/role_selection.gd`)
- Match HUD (`game/match/hud.gd`)

---

## 5. Lobby UI

Files: `ui/lobby/lobby.tscn` + `lobby.gd`

- Shell layout (wallpaper, veil, card, connect / lobby boxes) lives in the `.tscn`.
- Shared StyleBoxes under `ui/styles/` (`card_panel_style`, button / line-edit / item-list styles).
- Script wires WebSocket host/join, roster refresh, and continue.
- `NetworkManager` uses Godot's high-level multiplayer API over WebSockets. The game-owned server is authoritative; the first registered player is the lobby host.

Role selection follows the same pattern: `ui/role_selection/role_selection.tscn` shell + side-panel StyleBoxes; dynamic player rows and action buttons remain code-filled.

---

## 6. Sandbox chrome (debug)

File: `game/sandbox/sandbox_panel.gd`  
Visible when `LaunchOptions.sandbox_enabled` (debug builds, `--sandbox`, or browser builds; never for bots / headless). In browsers, shown only to the lobby host connected to a dedicated game server. Runner/Hunter actions request server-managed test bots, and Skip is enabled only during Runner preparation.

All god-mode chrome is **one tabbed panel** ("God mode", user request 2026-12-03 — it replaced five separate panels that overlapped and repeated buttons). It sits flush with the left edge (x 16, the HUD margin — same left edge as the minimap / match timer). Its position comes from the scene **`game/sandbox/sandbox_layout.tscn`** (one `GodMode` slot in the `LeftColumn` VBox), so it can be moved by hand in the editor; `game/sandbox/sandbox_layout.gd` (`SandboxLayout`, preloaded — no `class_name`) instantiates it. The yellow `EditorOutline` box is editor-only. `sandbox_panel.gd` owns the layout instance (group `sandbox_layout`). Units are logical pixels of the 1920×1080 base viewport. Offline check: `tools/test/test_sandbox_left_half.py`.

The panel has a **fixed size**: 260 × 48 minimized (header only, the default outside the sandbox), 260 × 760 open (16–276 × 12–772, above the match timer at y 870). Switching tabs never resizes it; a long page scrolls inside, and long button labels in rows are cut with "…" (full text as tooltip). `G` minimizes / expands it (ignored while a text field has focus); `F2` opens the balance editor. A shared status line under the pages shows the result of every button.

| Tab | Shown | Contents |
| --- | --- | --- |
| Sandbox | sandbox match | `SandboxControls` docked in: scenario name, play Runner / Hunter, Scenario / Restart / Exit, Start Crystals (Apply & Restart / Default) |
| Test | sandbox match | WP-32: Hunter level − / + / Lv 1 / Max, Choose skills, Reset skills; switches No skill cooldowns / Instant build (`GameManager.debug_*`, session-wide); Edit values (F2); crit / lifesteal / damage / regen / reset stat buttons |
| Dummies | while training dummies are on the map | HP, Invincible, Reset dummies, Clear DPS, DPS readout |
| Session | outside the sandbox | Host, Continue, Skip, Reset match; bots `+ Runner` / `+ Hunter` / 1H+2R, Headless (**on by default**), Godot path; open Lobby / Roles / Game directly (native only). Browser host: bot requests, continue, skip, reset |
| Log | always | Phase, peers, scrolling game log |

Deduplicated on purpose: the multiplayer Session tools are hidden in the sandbox (their Runner / Hunter / Reset buttons read like the sandbox's own Runner / Hunter / Restart / Exit and did nothing there); bot buttons are labelled `+ Runner` / `+ Hunter`; balance reset lives only in the F2 editor. Entering the sandbox opens the panel on its Sandbox tab. `SandboxControls` only use their own frame (a private copy of the layout under the HUD) when no god-mode panel exists, i.e. a release build started without `--sandbox`.

Match HUD status sits **top-center** (`hud.gd` `_layout_status`, not offset for the sandbox); the sandbox chrome starts below it. Bottom chrome is laid out at runtime in `game/match/hud.gd`: minimap bottom-left (220×146) with an elapsed-match timer tile directly above it (220×36), selection strip (~640×200) with Hunter Seek nested in an in-panel skill slot, Runner building/manage panel bottom-right (~420×600) with a pinned Upgrade/Destroy footer and 2-column structure stats, Hunter level-up rewards bottom-right **above** the selection band (~430×250). Settings gear docks **top-right** (not inside the build panel). Editor menu shells: `ui/hud/menus/{build,manage,selection}_menu.tscn`. Build vs manage visibility is gated by `HudMode`. Shared HUD widget: `ui/hud/widgets/stat_icon_row.tscn`. Sandbox: the god-mode panel's **Test** tab holds the stat buttons for combat FX testing.

**Left HUD dock (WP-41):** the Item Shop and the Research panel share one slim column on the left edge (`ui/hud/widgets/hud_dock.gd`): x 16–376, from y 136 (below the status line) down to 222 px above the bottom (clear of the match timer / minimap), no full-screen dim. Rows are `ui/hud/widgets/upgrade_row.gd` (340×48: icon, name + `Lv N`, effect line, price). Only one dock is open at a time. While the sandbox chrome column is visible (group `sandbox_layout`, checked on every open) the dock starts at x 288, right of the god-mode column. Close rules: `controls.README.md` (shop) and `research.README.md` §3.

### 6.1. Start-menu Sandbox (Runner + Hunter)

The lobby's **Sandbox** button (hidden in browsers; also `--scene=sandbox`) calls `GameManager.prepare_sandbox()` and opens the match scene offline with two characters: the Runner (peer 1) and a Hunter (peer 1000, `GameManager.SANDBOX_HUNTER_ID`). The Hunter phase is already open, both sides hold the scenario's Crystals (`docs/sandbox.README.md` §2), and they spawn 900 px apart (outside the Hunter's 500 acquisition range).

- **Switching:** click a character in the world, or use the Runner / Hunter buttons in the god-mode panel's *Sandbox* tab (`SandboxControls`; the buttons also center the camera). The selected character is the one you play: `GameManager.local_peer_id()` returns it, and the HUD, build panel, crystal bar, minimap colors, camera `F`, RMB commands and construction requests all follow it. Nothing else in the game knows about the sandbox.
- **Idle Hunter:** the Hunter you are not playing does not auto-acquire targets (it still finishes an explicit order you gave it before switching).
- **No match end:** a fallen character stays down; **Restart** respawns both and clears buildings, **Exit** returns to the start menu.
- Outside the sandbox `local_peer_id()` is simply the network peer id, so online play is unchanged.

---

## 7. Hunter skill effects in the world (WP-32)

Every player must be able to read what the Hunter is doing, without extra numbers. `SkillEffects` (`src/skills/skill_effects.gd`) is created as a child of every Hunter unit (`Unit._ready`), so fog / visibility hide it together with the Hunter. It only reads the replicated skill state (`Unit.skill_effect_left`, slot-based, any loadout), so host and clients draw the same.

| Skill | World effect |
| --- | --- |
| Sprint | Faint afterimages of the Hunter sprite behind him (5-sample ring buffer, every 0.05 s) |
| Breaker (armed) | The sword glows orange (additive pulse over the blade, `HunterWeapon.set_glow`) until the strike is used |
| Frenzy | Pulsing red aura ring under the Hunter |
| Plunder | Four light blue crystal sparks circling him |
| Phase | The unit draws him see-through (`Unit.PHASE_ALPHA`); a soft pale shimmer ring on top |
| Seek | Caster only: dashed aim ring at the cursor, then a blue ring around the revealed area (`SeekOverlay`, above the fog) and on the minimap |

Above the name label a small row of **status icons** (18 px, `SkillIcons`, dark backdrop) lists every running effect in the order Sprint, Breaker, Frenzy, Plunder, Phase. Aura and afterimages draw under the sprite (`z_index -1`), the icons above it. Cost: one `_process` per Hunter reading five timers; a layer only redraws while visible; no per-frame allocations. No cast sounds: `SoundManager` has no fitting positional one-shot yet. Test: `tests/skills/skill_effects_test.tscn`.

---

## 8. Related map / camera notes

- Active match map: `game/maps/volcano_map/volcano_map.tscn` (`assets/sprites/maps/volcano_map/map.png` ×4); the minimap shows the same art scaled to its 220×146 frame (3:2).
- Optional props + editor spawn-ring preview on the arena; gizmos hide at runtime.
- Camera overscroll, UI-aware edge scroll, and no kill-recenter: `docs/controls.README.md` §2.
- Optional style gallery: `ui/widgets/ui_kit/ui_kit.tscn`.
