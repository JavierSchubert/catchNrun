# Build panel button art — AI image prompts (WP-21 B)

Art slots for `HotkeyActionButton` (`ui/hud/widgets/hotkey_action_button.{tscn,gd}`), used by
every action in the build / manage panel (`ui/hud/building_panel/`).

**No code change is needed when the art arrives.** Drop the PNGs into this folder with the
exact file names below and let Godot import them (open the editor once, or
`godot --headless --import`). Until a file exists the widget falls back to the current
`BuildingIcons` / `StatIcons` textures and the `ui/styles/button_*_style.tres` styles. A
texture can also be assigned per button in the inspector (`art_icon`, `frame_*` exports);
an assigned texture wins over the file lookup.

## Shared rules (apply to every prompt)

- **Style:** match `assets/sprites/buildings/crystal_assets_128/` — painted, slightly
  chunky top-down fantasy game art; glowing faceted crystals (cyan / blue core, violet and
  gold accents) set in dark volcanic basalt with thin orange lava cracks; soft rim light from
  the top-left; clean readable silhouette; no photo-realism, no pixel art.
- **Palette:** basalt `#1c1f26`–`#2b2f38`, crystal cyan `#4fd8f2`, crystal blue `#2a7fd6`,
  violet `#8a5cf0`, gold trim `#f2d159`, lava `#ff7a1a`. Keep saturation moderate so white
  18 px caption text stays readable on top.
- **Background:** fully transparent (PNG, RGBA, straight alpha). No drop shadow outside the
  canvas, no text, no letters, no numbers, no hotkey glyphs — captions like `[W] Wall` are
  drawn by the game.
- **Framing:** subject centered, ~8 px transparent padding, readable when scaled down to
  28–56 px.

## Shared frame (nine-patch)

Size **256×96**, used as a nine-patch with a **24 px** margin on every side
(`HotkeyActionButton.FRAME_TEXTURE_MARGIN`), so keep all corner detail inside the outer
24 px and make the center flat and stretchable.

| File | Prompt |
| --- | --- |
| `button_frame_normal.png` | "Game UI button frame, 256x96, rounded rectangle of dark polished basalt stone with a thin gold metal rim and tiny cyan crystal studs in the four corners, flat dark center for text, subtle inner bevel, transparent background, painted fantasy style matching volcanic crystal tower assets" |
| `button_frame_hover.png` | Same as normal, "the rim glows brighter gold and the corner crystals emit a soft cyan glow, center slightly lighter" |
| `button_frame_armed.png` | Same as normal, "active / toggled state: the whole center fills with warm molten gold light, rim bright amber, corner crystals blazing; still flat in the center so dark text is readable" |
| `button_frame_disabled.png` | Same as normal, "desaturated grey stone, dull rim, crystals dark and unlit" |

## Icons

Size **128×128** each (shown at 56 px on build slots, 28 px inline on footer actions).

| File | Button | Prompt |
| --- | --- | --- |
| `build_wall_icon.png` | `[W] Wall` | "Short segment of fortified basalt wall with embedded blue crystals and a gold-capped top edge, three-quarter top-down view, transparent background" |
| `build_tower_icon.png` | `[T] Tower` | "Slim defensive crystal tower on a basalt base, a glowing cyan crystal at the top ready to fire, three-quarter top-down view, transparent background" |
| `build_mine_icon.png` | `[C] Mine` | "Crystal mine: basalt mound with a glowing cyan crystal cluster breaking out of it and a small lava vein, three-quarter top-down view, transparent background" |
| `build_heal_tower_icon.png` | `[H] Heal Tower` | "Support tower of pale basalt with a floating green-and-cyan healing crystal on top, soft green light rings pulsing outward, three-quarter top-down view, transparent background" |
| `build_research_center_icon.png` | `[R] Research` (WP-27) | "Research hall of violet-veined basalt with a glowing cyan crystal flask on top and small gold runes, three-quarter top-down view, transparent background" |
| `build_collector_hub_icon.png` | `[V] Collector` | "Small landing pad of dark steel and gold with a violet crystal silo behind it, three-quarter top-down view, transparent background" |
| `build_crystal_extractor_icon.png` | `[E] Extractor` | "Slim golden pump tower holding one tall glowing crystal, three-quarter top-down view, transparent background" |
| `research_icon.png` | `[E] Research` (Research Center selected) | "Open crystal tome with a floating cyan rune above its pages, violet glow, centered, transparent background" |
| `upgrade_icon.png` | `[W] Upgrade` (Wall) / `[C] Upgrade` (Crystal Mine) | "Upward-pointing faceted gold crystal arrow with cyan inner glow, centered, transparent background" |
| `destroy_icon.png` | `[D] Destroy` | "Cracking basalt block splitting apart with orange lava glow in the cracks and small debris, centered, transparent background" |
| `confirm_yes_icon.png` | `[D] Yes` | "Bright cyan crystal check mark with gold edge highlights, centered, transparent background" |
| `confirm_no_icon.png` | `[N] No` | "Dark red-orange lava crystal X shape with basalt edges, centered, transparent background" |
| `pick_damage_icon.png` | `[1] Damage` | "Sharp glowing cyan crystal shard projectile with a short motion trail, centered, transparent background" |
| `pick_speed_icon.png` | `[2] Speed` | "Three stacked cyan crystal chevrons pointing right with speed streaks, centered, transparent background" |
| `pick_crit_icon.png` | `[3] Crit` | "Gold crystal starburst impact with a small violet core, centered, transparent background" |
| `pick_range_icon.png` | `[4] Range` | "Cyan crystal targeting reticle with concentric range rings on basalt, centered, transparent background" |
| `pick_heal_amount_icon.png` | `[1] Amount` (Heal Tower) | "Large glowing green healing crystal droplet with a small gold plus sign, centered, transparent background" |
| `pick_heal_frequency_icon.png` | `[2] Frequency` (Heal Tower) | "Two concentric green-and-cyan healing pulse rings around a small crystal, centered, transparent background" |

## Wiring reference

`art_key` on each button instance in `ui/hud/building_panel/building_panel.tscn` selects the
icon file (`<art_key>_icon.png`). The frame files are shared by every `HotkeyActionButton`.
