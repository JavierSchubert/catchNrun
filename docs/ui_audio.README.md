# UI, Settings, and Audio

Owns lobby presentation, the persistent settings dock, audio buses / playlist behavior, and the debug sandbox chrome.

---

## 1. Autoloads

| Autoload | Script | Role |
| --- | --- | --- |
| `SettingsManager` | `autoloads/settings_manager.gd` | Loads / saves `user://settings.cfg`; syncs Music/SFX volume + mute onto `SoundManager`; optional fullscreen |
| `SoundManager` | `autoloads/sound_manager.gd` | SFX pool + music playlist; applies bus volumes; starts music at boot |
| `CursorManager` | `autoloads/cursor_manager.gd` | Context mouse cursor (`docs/controls.README.md` §6); off in headless runs and for bots |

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
| `COIN_DROP` | `assets/audio/sfx/coin_drop.mp3` | Structure bounty |
| the match sounds (`BLADE_SWING` … `DEFEAT`) | `assets/audio/sfx/*.wav` | §3.4; synthesised by `tools/make_sfx.py`, no licence needed |

UI clicks: `SoundManager.play_ui()` (also wired from `AnimatedButton` when `play_click_sound` is true).

World combat / economy feedback numbers (white / yellow / green / cyan crystal rise-and-fade) are local FX in `src/fx/floating_number.gd`, not audio — see `controls.README.md` §5.2.

### 3.4. Match sounds and warnings

`MatchFeedback` (`game/match/match_feedback.gd`, added by the match HUD; not on servers and bots) watches the replicated state ten times a second and plays the sounds. It sends nothing over the network.

- **In the world** (`SoundManager.play_sound_at`: quieter away from the screen centre, the same sound at most every 0.07 s): Hunter swing, hits on structures and units, Tower shot, skill cast, cliff jump, collapse, own structure finished. Whatever the fog hides is silent.
- **For the player:** own hit, level up, bounty, the last 5 s of the preparation, the horn when the Hunter arrives, victory / defeat.
- **Alarm:** an own structure off screen is hit → siren, `AlertBanner` below the objective (a click moves the camera there) and a red ping on the minimap. Once per attack: again only after 10 quiet seconds or 700 px away. Lost structures and caught Runners are announced too.
- **Heartbeat:** a Runner hears it while the Hunter is within `heartbeat_range` (`balance/rules/match.tres`, 900 px; 0 = off), faster the closer. It works through the fog on purpose: a warning, not a direction.

### 3.5. Objective

`ObjectivePanel` (top centre) replaces the old debug status line, which only the sandbox still shows. The title is the countdown or how many Runners are left; below it stands the next step and how to do it. The rules are in `MatchObjective` (`src/hud/match_objective.gd`): Runner Mine → Walls → Tower → Mine level 3 → Research Center; Hunter skill point → item → find a base. **Settings → Hints** hides the steps (`user://settings.cfg` `[player] hints`).

### 3.6. Fewer choices at first

`Guidance` (`src/hud/guidance.gd`), also switched off with **Settings → Hints**:

- The build menu shows the Research Center once the Runner has had a Tower, the Collector Hub and the Extractor once he has had a Research Center. A button that has appeared stays; the hotkeys and the sandbox are not affected.
- A gold frame **Recommended** marks one skill for the next point (the Hunter bot's own choice, `HunterBotBrain.rank_up_slot`) and one item in the shop (`Guidance.ITEM_ORDER`, one level each per round).

### 3.7. Result screen

`VictoryScreen` shows one table per side with what everybody did: `MatchStats` (`src/match/match_stats.gd`), counted on the host and sent with the result. Refunds do not count as earned Crystals. The best of the columns give **titles** (`MatchStats.TITLES`), at most one per player. A Catcher (`gameplay.README.md` §3.4) is listed in both tables.

**Rematch** (host or offline) starts the next match at once with the same players, sides and preparation time (`GameManager.rematch`). It is gone when a side has nobody left.

Tests: `tests/hud/match_guidance_test.tscn`, `tests/bots/practice_test.tscn`.

---

## 4. Settings dock (every scene)

Scene: `ui/widgets/settings_menu/settings_menu.tscn`  
Helper: `SettingsMenu.attach(parent)`

Layout:

- Gear button (`AnimatedButton` 64px) docks **top-right**: offsets L −88 / T 12 / R −16 / B 92, exposed as `SettingsMenu.DOCK_OFFSET_*` constants. It stays clear of the bottom-right build/manage panel.
- **Reserved gear area (WP-20 A):** `SettingsMenu.DOCK_RESERVED_RIGHT` = `DOCK_OFFSET_LEFT − DOCK_GAP` = −(88 + 12) = **−100**. Reserved for any top-right chrome placed left of the gear. Since 2026-11-28 all sandbox / god-mode chrome lives in the **left** half (§6), so nothing of it is near the gear or its audio overlay.
- Opens a settings overlay (`audio_overlay`) with Music + SFX rows (`audio_control_v2`, mute icons from `assets/sprites/buttons/sound.png` atlases) and the **Graphics** choice (`ViewQuality`: Auto / High / Medium / Low, saved in `user://settings.cfg`; applies at once). Auto starts high and steps down while a match stays below 50 fps; if even Low is no faster, it returns to High. **The overlay opens to the LEFT of the gear (WP-20 B):** `x = gear.x − overlay.width − 8`, `y = gear.y` (top-aligned with the gear), then clamped into the screen with a 16 px margin (`SettingsMenu._place_overlay`). A left click outside overlay and gear closes it (unchanged).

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

Role selection (`ui/role_selection/role_selection.gd`): two halves, Runners left and Hunter right (`RoleSide`). The whole half is the button that puts the player there (`GameManager.request_side`); the player's own figure for that side stands at the outer edge and melts into the panel (`ModelStage`, `blend`). Each half lists its players and has a **Change skin** button. Below are only the host's controls: resolve the vote, start the game (offline also: add a test player).

**Result screen** (`game/match/victory_screen.gd`, `VictoryScreen`): opens on `GameManager.match_finished` and shows the winning side, up to three winners as figures, the match time and what the win did for the player's skins (`GameManager.last_result`). **Back to the lobby** is the host's and takes everybody along; other players can leave the match. Online everybody returns by itself after `result_screen_seconds` (`balance/rules/match.tres`).

### 5.1. Skins

`SkinScreen` (`ui/skins/skin_screen.gd`): a Runner and a Hunter tab, a switch between light and dark skins, five cards (level 1-5) and the chosen figure turning in 3D. The **Skins** button is in the start menu, in the lobby, in the role selection (**Change skin** on each side) and in the sandbox controls (god-mode panel, Game tab); in the sandbox the characters change at once.

Skins are earned (`SkinProgress`, `src/progression/skin_progress.gd`), separately for Runner and Hunter:

1. The light skin of level 1 is free. Every `wins_per_skin` wins in the role (`balance/rules/match.tres`, 2) unlock the light skin of the next level.
2. When all five light skins are there, `wins_per_skin` wins wearing the light skin of a level unlock the dark skin of the same level.

Only a match with an opponent counts, never the sandbox. A locked card shows the wins so far and can be looked at, but not worn; the sandbox lets it be tried on without keeping it. The wins are saved on the player's computer (`skin_wins` in `user://settings.cfg`), and the host takes over the skin a client sends.

A skin is a number 0-9 per role: 0-4 light, 5-9 dark. Both versions share the model; `ModelView.wear` changes the colour image. `art/game/skins.py` makes the second one.

The choice is one skin per role, saved in `user://settings.cfg` (`SettingsManager.skins`) and used for every new match. `GameManager.set_skin` puts it into the roster (`players[peer]["skins"]`) up to the start of the match; read it with `skin_of(peer, role)`.

### 5.2. Icons

Stat, skill, currency and settings icons are drawn by `art/icons/make_icons.py` in the look of the 3D models (gold plating, dark steel, cut crystals). Change or add one there, run the script, then the Godot import. Portraits and structure icons are pictures of the models themselves (`ModelPictures`).

---

## 6. Sandbox chrome (debug)

File: `game/sandbox/sandbox_panel.gd`  
Visible when `LaunchOptions.sandbox_enabled` (debug builds, `--sandbox`, or browser builds; never for bots / headless). In browsers, shown only to the lobby host connected to a dedicated game server. Runner/Hunter actions request server-managed test bots, and Skip is enabled only during Runner preparation.

All god-mode chrome is **one panel with four tabs** ("God mode", user request 2026-12-03 — it replaced five separate panels that overlapped and repeated buttons; reworked 2026-12-04: wider, every value once, collapsible categories, All values as a tab). It sits flush with the left edge (x 16, the HUD margin — same left edge as the minimap / match timer). Its position comes from the scene **`game/sandbox/sandbox_layout.tscn`** (one `GodMode` slot in the `LeftColumn` VBox), so it can be moved by hand in the editor; `game/sandbox/sandbox_layout.gd` (`SandboxLayout`, preloaded — no `class_name`) instantiates it. The yellow `EditorOutline` box is editor-only. `sandbox_panel.gd` owns the layout instance (group `sandbox_layout`). Units are logical pixels of the 1920×1080 base viewport. Offline check: `tools/test/test_sandbox_left_half.py`.

The panel has a **fixed height**: 460 × 48 minimized (header only, the default outside the sandbox), 460 × 760 open (16–476 × 12–772, above the match timer at y 870). On the **All values** tab it is 800 wide (file list + values side by side). Switching tabs never changes the height; a long page scrolls inside, and long labels are cut with "…" (full text as tooltip). `G` minimizes / expands it (ignored while a text field has focus); `F2` opens All values on the file Inspect shows, `F2` again or `Esc` goes back to the previous tab. While the **scenario picker** is open (it has its own full-screen layer, 120, above the panel's 100) the panel shrinks to its header and reopens afterwards, so the two never overlap. A shared status line under the pages shows the result of every button.

| Tab | Contents |
| --- | --- |
| Game | Collapsible categories (▾ / ▸, open state kept for the session). **In the sandbox:** *Sandbox* — `SandboxControls` docked in: scenario name, play Runner / Hunter, Scenario / Restart / Exit, Start Crystals (Apply & Restart / Default). **Outside it:** *Session* — Host, Continue, Skip, Reset match; *Bots* — `+ Runner` / `+ Hunter` / 1H+2R, Headless (**on by default**), Godot path; *Open a screen directly* — Lobby / Roles / Game (native only; browser host: bot requests, continue, skip, reset). **Always:** *Switches* — No skill cooldowns / Instant build (`GameManager.debug_*`, session-wide) |
| Inspect | `ui/sandbox/inspect_view.gd` (`SandboxInspectView`): what you selected (nothing selected → the character you play; **Follow selection** off pins it). Header with icon, name, level and balance file; actions for this entity only — Heal / Destroy (structures), Heal + Hunter Lv − / + / Lv 1 / Max, Choose skills…, Reset skills (Hunter), Dummy HP / Invincible / Reset dummies / Clear DPS + DPS readout (training dummy); a field filter; then the file's values (`SandboxValuesPane`) |
| All values | `ui/sandbox/all_values_view.gd` (`SandboxAllValuesView`, replaces the full-screen F2 editor): search over files and field names, the files in collapsible groups (Rules, Buildings, Units, …; edited files marked "•" in amber), the chosen file's values as in Inspect (tables in 4 columns), **Reset all** |
| Log | Phase, peers, scrolling game log |

**Values (Inspect and All values, `ui/sandbox/values_pane.gd` + `value_section.gd`):** one card per category — Health, Combat, Movement & senses, Defense, Healing, Growth per level, each per-level table (HP per level, Cost per upgrade, …), Economy, Cost, Build time, General — with icon, "N changed" badge and a summary when closed ("12 levels · 240 → 6.5k"). Rows: icon, label, "was X" when edited, spin box, unit (px, px/s, s, ×); a changed label turns amber. Nested StatBlocks (`base_stats`, `tower_base_stats`) are merged into these categories. Fields the game does not read are hidden behind "N fields hidden — the game does not read them" with the reason (`src/sandbox/balance_layout.gd`). Footer: where the edit is live ("Live on 4 Towers"), changes in this file, Reset, Save to .tres.

Deduplicated on purpose: the multiplayer Session tools are hidden in the sandbox (their Runner / Hunter / Reset buttons read like the sandbox's own and did nothing there); bot buttons are labelled `+ Runner` / `+ Hunter`. Values have **one owner**: the old "Crit +25%"-style buttons (temporary modifiers on one unit) are gone — Inspect and All values edit the balance value itself through `SandboxBalanceTuner`, so it can be reset and saved, and both tabs show the same number. **Each value is offered once, where it takes effect:** a field the game ignores (`base_hp` / `base_cost` when the per-level table is filled, `tower_base_stats.max_health`, the Runner's / Hunter's `move_speed` and `attack_interval` beside their base stats, `luck`, `magic_damage`) is hidden with its reason. Enum fields (`kind`, `role`) are identity, not balance, and are not offered. Entering the sandbox opens the panel on its Game tab. `SandboxControls` only use their own frame (a private copy of the layout under the HUD) when no god-mode panel exists, i.e. a release build started without `--sandbox`.

**Look** (`ui/sandbox/god_mode_style.gd`, one Theme on the panel): dark panel and cards, header "★ GOD MODE" with a scenario chip and a `− G` / `+ G` toggle (tooltip Expand / Minimize), tabs as a strip with the selected one a blue pill, every category a `GodModeFold` card (chevron, coloured line icon, title, amber "N changed" badge, summary on the right). Icons are line icons drawn from SVG path data at runtime (`GodModeStyle.ICONS`, no image files); a balance field's icon comes from its name (`FIELD_ICON_KEYS`). Values are plain number fields (Enter or click away writes; amber border + "was 100" when changed), per-level tables a grid of "L1 [value]" cells. Footer: green "● Live on N …", amber change count, Reset, primary **Save to .tres**.

Match HUD status sits **top-center** (`hud.gd` `_layout_status`, not offset for the sandbox); its band starts at x 488 (`STATUS_LEFT`), clear of the 460 px god-mode column, in every match. Bottom chrome is laid out at runtime in `game/match/hud.gd`: minimap bottom-left (220×146) with an elapsed-match timer tile directly above it (220×36), selection strip (~640×200) with Hunter Seek nested in an in-panel skill slot, Runner building/manage panel bottom-right (~420×600) with a pinned Upgrade/Destroy footer and 2-column structure stats, Hunter level-up rewards bottom-right **above** the selection band (~430×250). Settings gear docks **top-right** (not inside the build panel). Editor menu shells: `ui/hud/menus/{build,manage,selection}_menu.tscn`. Build vs manage visibility is gated by `HudMode`. Shared HUD widget: `ui/hud/widgets/stat_icon_row.tscn`. Sandbox: combat values are tuned in the god-mode panel's **Inspect** / **All values** tabs.

**Left HUD dock (WP-41):** the Item Shop and the Research panel share one slim column on the left edge (`ui/hud/widgets/hud_dock.gd`): x 16–376, from y 136 (below the status line) down to 222 px above the bottom (clear of the match timer / minimap), no full-screen dim. Rows are `ui/hud/widgets/upgrade_row.gd` (340×48: icon, name + `Lv N`, effect line, price). Only one dock is open at a time. While the sandbox chrome column is visible (group `sandbox_layout`, checked on every open) the dock starts at x 488, right of the god-mode column. Close rules: `controls.README.md` (shop) and `research.README.md` §3.

### 6.1. Start-menu Sandbox (Runner + Hunter)

The lobby's **Sandbox** button (hidden in browsers; also `--scene=sandbox`) calls `GameManager.prepare_sandbox()` and opens the match scene offline with two characters: the Runner (peer 1) and a Hunter (peer 1000, `GameManager.SANDBOX_HUNTER_ID`). The Hunter phase is already open, both sides hold the scenario's Crystals (`docs/sandbox.README.md` §2), and they spawn 900 px apart (outside the Hunter's 500 acquisition range).

- **Switching:** click a character in the world, or use the Runner / Hunter buttons in the god-mode panel's *Game* tab (`SandboxControls`; the buttons also center the camera). The selected character is the one you play: `GameManager.local_peer_id()` returns it, and the HUD, build panel, crystal bar, minimap colors, camera `F`, RMB commands and construction requests all follow it. Nothing else in the game knows about the sandbox.
- **Idle Hunter:** the Hunter you are not playing does not auto-acquire targets (it still finishes an explicit order you gave it before switching).
- **No match end:** a fallen character stays down; **Restart** respawns both and clears buildings, **Exit** returns to the start menu.
- Outside the sandbox `local_peer_id()` is simply the network peer id, so online play is unchanged.

---

## 7. Hunter skill effects in the world (WP-32)

Every player must be able to read what the Hunter is doing, without extra numbers. `SkillEffects` (`src/skills/skill_effects.gd`: rings on the ground, status icons) is a child of every Hunter unit (`Unit._ready`), `UnitEffects` (`src/world3d/unit_effects.gd`: effects on the body) of his 3D model, so fog / visibility hide both together with the Hunter. They only read the replicated skill state (`Unit.skill_effect_left`, slot-based, any loadout), so host and clients draw the same.

| Skill | World effect |
| --- | --- |
| Sprint | A streak of light behind him |
| Breaker (armed) | His blades glow orange until the strike is used |
| Frenzy | Red edge on the body, pulsing red ring on the ground |
| Plunder | Light blue crystals circling him |
| Phase | See-through (`Unit.PHASE_ALPHA`) with a pale edge; a soft pale ring on the ground |
| Seek | Caster only: dashed aim ring at the cursor, then a blue ring around the revealed area (`SeekOverlay`, above the fog) and on the minimap |

Above the name label a small row of **status icons** (18 px, `SkillIcons`, dark backdrop) lists every running effect in the order Sprint, Breaker, Frenzy, Plunder, Phase. Cost: one `_process` per Hunter reading five timers; a ring only redraws while visible. No cast sounds: `SoundManager` has no fitting positional one-shot yet. Tests: `tests/skills/skill_effects_test.tscn`, `tests/world3d/world3d_test.tscn`.

---

## 8. Related map / camera notes

- Active match map: `assets/maps/volcano_map/volcano_map.tscn` (docs/volcano_map.README.md §3); the minimap shows a picture of the 3D map (`ModelPictures.MINIMAP`), scaled to its 220×146 frame (3:2).
- Optional props + editor spawn-ring preview on the arena; gizmos hide at runtime.
- Camera overscroll, UI-aware edge scroll, and no kill-recenter: `docs/controls.README.md` §2.
- Context mouse cursors (sword, wrench, heal cross, ...): `docs/controls.README.md` §6.
- Optional style gallery: `ui/widgets/ui_kit/ui_kit.tscn`.
