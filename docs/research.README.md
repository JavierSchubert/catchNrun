# Research (WP-27)

The Runner's long-term progression: a **Research Center** researches upgrades that give Towers a role against the Hunter, make the base tougher, and improve the Runner's own character. Requirements: `docs/progression_rework.README.md` §5 (F-1 … F-9) and §6 (U-4, U-5). Until resonance crystals land (WP-29), research is paid with Crystals.

## 1. Research Center

| | Lv 1 | Lv 2 | Lv 3 |
| --- | ---: | ---: | ---: |
| Cost (Crystals) | 800 | 4000 | 15000 |
| HP | 400 | 700 | 1100 |
| Build time | 12 s | 20 s | 30 s |
| Research tier opened | 1 | 2 | 3 |

- Build key `R` in the build panel, 2 × 2, **one per player** (`ConstructionManager.is_capped`, same rule as the Crystal Mine). Upgrade with `[R] Upgrade`.
- Data: `balance/buildings/research_center.tres` (kind `RESEARCH_CENTER`, `research_cancel_refund` = 0.5). Scene: `src/buildings/research_center.tscn`. HUD icon: picture of the 3D model (`ModelPictures`).

## 2. Research system

The logic lives in `ResearchLab` (`src/research/research_lab.gd`), a component every Research Center creates in `Building._ready`. The building only hooks it in: `_tick_active` ticks it (IDLE and UPGRADING — an upgrade does not pause research), `_on_died` / `server_demolish` notify it.

```text
Runner clicks a research card
-> ConstructionManager.request_start_research(center, id)      (RPC to the host)
-> host: _own_lab(peer, center)   own Research Center, Runner gate (HudMode.is_active_runner)
-> ResearchLab.start_status(id)  NOT_READY (center being built) / UNKNOWN / MAXED / NEEDS_TIER
                                 (def.tier_for_level(next) > center level) / NEEDS_REQUIREMENT / NEEDS_TOTAL
                                 (def.requires_total finished levels) / BUSY / OK
-> try_spend_crystals(cost_for_level(next))
-> center.research_id / research_left / research_total   (replicated via building.tscn)
-> host ticks the countdown; at 0: GameManager.set_research_level(owner, id, next)
```

- **One research at a time** per center (= per player, one center each).
- **Countdown**: `seconds_for_level(next)`; every peer sees the progress (replicated `research_left` / `research_total`). The sandbox "Instant build" switch also makes research instant.
- **Cancel** (owner, panel button) refunds `research_cancel_refund` × the price paid (50 %). The same refund applies when the center is **destroyed or demolished** mid-research.
- **Finished research belongs to the player** (`GameManager.players[peer]["research"]`, replicated with the roster): it survives the center's destruction. Read it with `GameManager.research_level(peer, id)` / `research_levels(peer)`; `research_changed` fires on the host when a level is set.
- Catalog and rules: `ResearchCatalog` (`src/research/research_catalog.gd`; 15 research, `in_tab`, `start_status`, `status_text`), one `ResearchDef` per research in `balance/research/<id>.tres` (tab, tier, max level, requirement, per-level cost / seconds / value).
- Host checks every request; a client only sends `request_start_research` / `request_cancel_research`.

## 3. Research panel (U-4)

`ui/hud/research_panel/research_panel.{gd,tscn}` (`ResearchPanel`, group `research_ui`). Since WP-41 a slim **left dock** like the Item Shop (`ui/hud/widgets/hud_dock.gd`: 360 px wide, below the status line, above the match timer), with **no full-screen dim**; the world stays visible and clickable:

- **Belongs to the selection** (StarCraft-style): it opens when exactly one own Research Center gets selected, or with `[E] Research` in the building panel, and **closes as soon as the selection changes** (another unit / building, LMB into empty space). No "Done" button. It also closes on `Esc`, RMB on the dock, the small `×`, and by itself when the center is gone. Clicks on other HUD panels (e.g. `[R] Upgrade` of the selected center) keep it open. Opening the Item Shop closes it.
- Tabs **Tower / Base / Character** (`ResearchDef.Tab`), one slim 340×48 row (`ui/hud/widgets/upgrade_row.gd`) per research: stat icon, name + `Lv N`, what the next level does (`ResearchPanel.effect_parts`, e.g. `-30 %` `speed`), price on the right (green / red); `Max` at the top level. The description lives in the tooltip.
- A row that cannot start is dimmed (`disabled`); its tooltip names the reason (`ResearchCatalog.status_text`, e.g. "Needs Research Center Lv 2", "Needs research: Wall Shield", "Another research is running") or "Not enough Crystals".
- The running research shows a progress strip and the seconds left on its row; **Cancel research (refund N)** stops it.

## 4. Tower specialization (U-5)

- An own Tower without a specialization shows `[1] Focus` `[2] Frost` `[3] Wound` `[4] Warden` in the building panel (keys `1`–`4`). A button is disabled until its research (`ResearchCatalog.research_for_spec`) is at least level 1; the tooltip says what is missing.
- Click / key → `ConstructionManager.request_specialize` → host checks `Building.can_specialize` (own finished Tower, no spec yet, research done) → `Building.tower_spec` (replicated). **Free, once, never switched.**
- The building panel and the selection panel show the chosen specialization on the Tower.

## 5. Tests

- `tests/research/research_center_test.tscn`: one center per player, start rules (not ready, tier, unknown), start / charge / countdown / finish, one at a time, cancel refund, requirement and max level, destroy and demolish refund, finished research survives, another player cannot start / cancel, building panel (`[R]`, `[E]`), research panel (tabs, locked reason, progress, cancel, Esc, closes when the center is gone), specialization buttons.
- `tests/construction/tower_spec_test.tscn`: `Building.can_specialize` rules.
- `tests/balance/balance_data_test.tscn`: the 15 research definitions.
- `tools/test/test_wp27_research_ui.py`: wiring.

## 6. Effects

What each research does in play. Strength = the **owner's** research level (`GameManager.research_level`); values live in `balance/research/<id>.tres` (`metadata/effect` explains each table).

### Tower (specializations)

A Tower takes **one** specialization, free, once, never switched (`Building.tower_spec`, chosen through `ConstructionManager.request_specialize` when `Building.can_specialize` allows it). The strength is the **owner's** research level of that specialization (`Building.spec_level()`). Logic: `src/research/tower_specialization.gd` (Tower side) and `src/units/status/hunter_status.gd` (status effects on the Hunter).

| Spec | Research | Lv 1 / 2 / 3 | How it works |
| --- | --- | --- | --- |
| Focus | `tower_focus` | +10 / 12.5 / 15 % per second, up to +50 / 75 / 100 % | Damage of the next shot rises with the seconds the Tower holds the **same** Hunter in range (`secondary` per second, capped at `value`). It restarts at 0 when the Tower switches to another target or loses its target (F-8). |
| Frost | `tower_frost` | −20 / 30 / 40 % for 2 s | Every landed shot slows the Hunter's **movement and attack speed** (`value`, `duration`). |
| Wound | `tower_wound` | −40 / 60 / 80 % for 3 s | Every landed shot cuts the Hunter's **health regeneration and lifesteal chance**. The cut is a PERCENT modifier, applied after flat bonuses, so Frenzy's and Bloodthirst's lifesteal shrink too. |
| Warden | `tower_warden` | +25 / 40 / 60 % range | A PERCENT `ATTACK_RANGE` modifier on the Tower (attack and acquisition range). |

- **Status effects (F-7):** Frost and Wound run on the Hunter as timers, host-side (`Unit.apply_tower_status`). A new hit resets the timer to the full duration; when two Towers of different research levels hit, the stronger effect wins. A shot that Phase swallowed (0 damage) applies nothing. The seconds left and the strength are replicated on the Unit (`status_frost_left` / `_value`, `status_wound_left` / `_value`), so every peer builds the same stat cuts (movement, attack speed, regeneration, lifesteal in the selection panel) and draws the same **tint**: Frost bluish, Wound reddish, both together a purple mix. `Unit.appearance()` returns the tint as RGB and Phase's see-through as alpha; the 3D model shows it.
- **Applies at once (F-9):** every Tower re-reads its (spec, research level) on each tick (host) and on each sync (clients) and rebuilds its stats when either changed, so choosing a spec or finishing a research level changes existing Towers immediately.
- Tests: `tests/research/tower_research_test` (every spec at Lv 1–3, Focus reset, refresh / expiry, Frenzy lifesteal under Wound, Phase, replicated values, tint).

### Base

Code: `src/research/base_research_effects.gd` (`BaseResearchEffects`) with hooks in `Building`. Tests: `tests/research/base_research_test`.

| Research | Tier | Level 1 / 2 / 3 | How it works |
| --- | --- | --- | --- |
| Wall Shield | 2 | Shield of 20 / 35 / 50 % of the Wall's max HP | `Building._shield_for_level`. Recharge as `BuildingDef.shield_recharge_delay` / `_per_second` (6 s, then 5 % per second). F-9: Walls that already stand get it the moment the research finishes (`Building._on_research_changed` → `refresh_research_shield`; the new shield starts full). Follows every Wall level-up. Other players' Walls are unaffected. |
| Emergency Heal | 2 | Burst of 20 / 30 / 40 % of max HP | Per Heal Tower: when an own structure in its radius drops below 35 % HP (`threshold`), the most-hurt one gets the burst at once; then the tower waits 15 s (`cooldown`, `Building._emergency_cooldown_left`). |
| Shield Restore | 3, needs Wall Shield | Pulses refill shields by 50 / 100 % of the heal (2 levels) | `Building._heal_pulse`: after the HP heal, `ShieldComponent.restore(heal × share)`. A Wall with full HP but a dented shield counts as a heal target. Without Wall Shield it does nothing, even if the level was set by hand. |
| Mineral Mining | 1, needs 2 finished research levels | 2 / 3 / 4 Minerals per load | Unlocks digging at mineral deposits (`MineralMining`, `economy.README.md` §2.3). Tests: `runner_research_test`. |
| Crystal Extractors | 2 for levels 1–3, 3 for levels 4–6 | Extractor tier 1 … 6: +32 / 64 / 128 / 256 / 512 / 640 per tick | Unlocks the tier for placing (`economy.README.md` §2.2). The only research whose tier rises with its level (`ResearchDef.tier_per_level`). Tests: `research_center_test`. |
| Mineral Collectors | 3, needs Mineral Mining | 1 / 2 / 3 Collector Hubs | `ConstructionManager.limit_for`; `economy.README.md` §2.4. Tests: `research_center_test`, `runner_research_test`. |
| Repair Efficiency | 1 | Repair +25 / 50 / 75 % | `RunnerResearchEffects.repair_multiplier` in `Unit.server_repair_tick` (Runner repair channel). |

### Character

Code: `src/research/runner_research_effects.gd` (`RunnerResearchEffects`, one per Runner unit, created in `Unit._ready`) and `src/skills/dodge_roll.gd` (`DodgeRoll`). HUD: `ui/hud/runner_dodge_slot.gd`. Tests: `tests/research/runner_research_test`.

| Research | Tier | Level 1 / 2 / 3 | How it works |
| --- | --- | --- | --- |
| Toughness | 1 | +25 / 50 / 75 max Health | FLAT `MAX_HEALTH` modifier, rebuilt on every peer when the level changes; the host fills the new HP (`Unit._apply_derived_stats`). |
| First Aid | 1 | 2 / 4 / 6 HP per second | Starts 5 s (`duration`) after the last HP loss (`Unit._on_health_changed_for_regen` → `on_damage_taken`); host-only, on top of any role regeneration (a Runner has none). Regen popups batched to ≥ 1 HP. |
| Light Feet | 2 | +6 / 10 / 15 % movement speed | PERCENT `MOVEMENT_SPEED` modifier, only while no living Hunter is within 600 px (`threshold`); checked every 0.2 s on every peer. F-6 / A-5: near a Hunter the Runner is never faster than the Hunter's base speed (220 vs 230). |
| Dodge Roll | 2 | Cooldown 20 / 16 / 12 s | `Space` (controls.README.md §1.6.0): 150 px (`threshold`) in 0.25 s (`duration`) along the current movement, or toward the cursor while standing still. Host-validated (`Unit.request_dodge` / `_submit_dodge` / `_server_dodge`): researched, alive, match phase, off cooldown. `move_and_collide` — Walls and the map edge stop it. Interrupts the move order and a repair; the command queue stays. No invulnerability. The owner's HUD gets the cooldown via `_rpc_dodge_started`; the Dodge slot (same look as the Hunter skill bar: key `SP`, level pips, cooldown sweep) shows in the selection panel's skill slot while the researched Runner is selected. |
