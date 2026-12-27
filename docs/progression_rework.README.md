# Requirements Specification (Lastenheft): Progression Rework

- **Status:** Agreed in the design discussion of 2026-11-30. Implementation follows the plan in §9.
- **Packages:** WP-32 (Hunter), WP-33 (Runner curves + structures), WP-27 (Research Center). See `tasks/working_packages.README.md`.
- **All numbers** are starting values for playtesting. They live in `.tres` files under `balance/`, never in code. Each number comes from a model, not a playtest (§8).

## 1. Goals

1. **Every level is harder than the one before.** An upgrade costs more per unit of benefit than the previous one, but each level still gives a visible reward.
2. **The Hunter's progression changes how he plays,** not only his numbers:
   - Levels give **skill points** (Q/W/E/R).
   - Crystals buy **distinct items**.
3. **No snowball from farming:** hitting Walls must not level the Hunter to the maximum within minutes.
4. **The Runners get depth through research.**
   - The Research Center gives Towers a **role** against the Hunter (drive away, slow, wound), instead of more DPS.
   - The Runner's own character can be researched (survive, travel, escape).
5. **The Tower can kill the Hunter** (this ends the match, as it already does), but an early Hunter has time to retreat.

## 2. Out of scope

Resonance crystals, deposits and mining research (WP-29), collector NPCs (WP-30), several Hunters / infection (WP-31), pathfinding (WP-26) and the farm-loop limit (WP-28). Until WP-29, research is paid with Crystals.

## 3. Hunter (WP-32)

### 3.1 Levels and XP

| ID | Requirement |
| --- | --- |
| H-1 | Max Hunter level **18**. |
| H-2 | XP per point of damage: **0.15 against structures**, **1.0 against Runners**. Hunting pays more than farming. |
| H-3 | XP to the next level: **200 × 1.2^(L−1)** (`balance/progression/xp_curve.tres`). |
| H-4 | Base stats grow **automatically per level** (`balance/units/hunter.tres`): Health 160 **+22**, Melee damage 22.5 **+1.8**, Regeneration 3 **+0.25** per level. Since WP-39 (2026-12-02): Regeneration **6 +0.5** per level, ×10 in the shop sanctuary (`stats.README.md`). |
| H-5 | Each level grants **1 skill point**, level 1 included (18 points = 3 × 5 + 3). |
| H-6 | The random level-up stat cards (rarity, luck) are removed. The `LUCK` stat stays in the enum (append-only) but nothing grants it. |

### 3.2 Skills

The Hunter has **four slots Q / W / E / R** and picks them from a **pool of six skills** (added 2026-11-30): **three basic skills** for Q / W / E (in pool order) and **one ultimate** for R. Default (no pick, bots): Seek, Sprint, Breaker, Frenzy.

| Pool | Skill | Ranks | Values per rank (1 … 5 / 1 … 3) |
| --- | --- | --- | --- |
| Basic | **Seek**: reveals a small area you click, anywhere on the map, ignoring cliffs (WP-43; was Runner arrows on the minimap) | 5 | Radius 250 / 275 / 300 / 325 / 350 px · Duration 6 / 7 / 8 / 9 / 10 s · Cooldown 40 / 36 / 32 / 28 / 24 s |
| Basic | **Sprint**: movement burst | 5 | Speed +40 / 45 / 50 / 55 / 60 % · Duration 2.0 / 2.25 / 2.5 / 2.75 / 3.0 s · Cooldown 16 / 15 / 14 / 13 / 12 s |
| Basic | **Breaker**: the next hit is a heavy strike | 5 | Damage ×1.5 / 1.75 / 2.0 / 2.25 / 2.5, against structures **×2 more** · Cooldown 10 / 9 / 8 / 7 / 6 s |
| Basic | **Plunder**: more Crystals while farming | 5 | Crystals from damage ×2 / 2.25 / 2.5 / 2.75 / 3 · Duration 6 / 7 / 8 / 9 / 10 s · Cooldown 45 / 42 / 39 / 36 / 33 s |
| Ultimate | **Frenzy**: attack frenzy | 3, from Lv 6 / 11 / 16 | Duration 6 / 8 / 10 s · Attack speed +60 / 120 / 200 % (2026-12-27) · Lifesteal chance +30 / 40 / 50 %, amount +4 / 6 / 8 · Cooldown 90 / 75 / 60 s |
| Ultimate | **Phase**: escape | 3, from Lv 6 / 11 / 16 | Invulnerable for 2 / 2.5 / 3 s; can move, **cannot attack**; drawn see-through · Cooldown 60 / 50 / 40 s |

| ID | Requirement |
| --- | --- |
| H-17 | **Loadout pick** during the Runner preparation (the Hunter waits anyway): `HunterLoadoutPanel`, cards in the StatUpgradeCard look, a picked card glows in its slot colour and shows its key. Every complete pick goes to the host (`GameManager.request_hunter_loadout`, roster entry `skills`); the Hunter spawns with it. Fixed once the Hunter phase starts. The sandbox can re-pick any time (resets the ranks). |
| H-18 | Every loadout costs exactly 18 points (3 × 5 + 3), so the point rules (H-5, H-8) are unchanged. The level-up popup and the skill bar stay at four slots. |
| H-19 | Plunder multiplies only the Crystals from the Hunter's damage (H-14), against structures and Runners; XP is unchanged. |
| H-20 | Phase: `HealthComponent.invulnerable` on the host (Towers and melee apply 0 damage); the Hunter keeps his target and resumes attacking when Phase ends. |

| ID | Requirement |
| --- | --- |
| H-7 | A skill at rank 0 cannot be cast. Seek no longer starts unlocked; the first point decides. |
| H-8 | The ultimate can only take its first point at Lv 6, its second at Lv 11 and its third at Lv 16. Basic skills: at most **ceil(level / 2)** ranks (LoL rule), so one skill cannot reach rank 5 at Lv 5. |
| H-9 | Spending a point is host-validated: skill, rank limit and available points. A client only sends the request. |
| H-10 | Sprint is a plain speed bonus (no dash, no collision changes). Frost (Runner research) still applies on top. |
| H-11 | Breaker charges the **next** melee hit within 4 s after the cast; then the strike is gone. |
| H-12 | Frenzy uses the existing lifesteal model (chance + amount). Wound (Runner research) reduces it. |
| H-13 | One `.tres` per skill with per-rank tables (`balance/skills/<id>.tres`, extending `SkillDef`). |

### 3.3 Item shop

> **Since 2026-12-27:** nine items (new: Swift Claws = attack speed, Keen Eye = crit chance, Executioner = crit damage) with ten cheaper, growing levels each and an inventory of six slots; the current table is in `economy.README.md` §4.1. Below is the first version.

| Item | Per level (3 levels) | Price Lv 1 / 2 / 3 |
| --- | --- | --- |
| Siege Hammer | +20 % damage against structures | 1000 / 5000 / 25000 |
| Blade | +10 % melee damage | 1000 / 5000 / 25000 |
| Armor | +10 Defense | 1000 / 5000 / 25000 |
| Bloodthirst | +10 % lifesteal chance, +3 lifesteal amount | 1000 / 5000 / 25000 |
| Boots | +5 % movement speed | 1000 / 5000 / 25000 |
| Vitality | +60 Health, +1 Regeneration | 1000 / 5000 / 25000 |

| ID | Requirement |
| --- | --- |
| H-14 | Crystals per point of damage: **0.05** (today 0.2), against structures and Runners alike. **Rebalance 2026-12-02: 1.0** (all Crystal numbers ×10, Hunter income ×2 on top). |
| H-15 | The eight stackable stat items are replaced by the six items above. Selling refunds the price of the last level (buy → sell stays neutral, WP-23). |
| H-16 | "Damage against structures" is a new modifier, applied only when the target is a structure. |
| H-21 | **Farm rate in the HUD** (done): no Crystal number in the world; the top resource bar shows the Hunter's income over the last 5 s as `+X/s`, like a Runner's Mine income. |
| H-22 | **Structure bounty** (decided 2026-11-30; **implemented in step 4**: `GameManager.award_structure_bounty`, `Building.server_demolish`, `hunter_structure_bounty_share` / `bounty_deny_window` in `balance/rules/economy.tres`, `tests/construction/structure_bounty_test`): when the Hunter destroys a structure he gets **15 + 30 % of the Crystals invested in it** (base **150** since the ×10 rebalance 2026-12-02) (all levels; raised 2026-12-01 from 20 % without base, so destroying pays noticeably more, also early: Lv 1 Wall 17 instead of 2, Lv 11 Mine ~4 140), on top of the 0.05 per damage. Repair, heal and shields only delay the kill; they never create extra bounty. A structure the owner demolishes within 10 s after a Hunter hit still pays the Hunter. The payout pops once next to the balance in the top bar. Rejected: bounty per point of damage (repair farming) and a per-structure loot pool (exploitable). |
| H-23 | **Item prices** follow the bounty economy (model 2026-11-30, 20 % share): **100 / 500 / 2 500** per level (6 levels by ~min 7, 12 by ~min 14, all 18 by ~min 23). *Step 4: set in `balance/shop/items/*.tres`; still to calibrate in a playtest with real kill times.* Open: a bounty for killing a Runner. |

## 4. Runner curves and structures (WP-33)

> **Rebalance 2026-12-02 (user decision):** all Crystal numbers ×10 (start 200, items 1000 / 5000 / 25000, research and Research Center ×10, Hunter 1.0 per damage, bounty base 150); Crystal Mine output 20 … 540 per tick (270 / s at Lv 11), cost 160 … 26,000, payback 70 → 400 s, maxed after 15–20 min with ~30 % of the income spent elsewhere; Wall / Tower / Heal Tower cost ×1.35, max level 12, Wall HP ×1.25, Tower damage and Heal ×1.2 per level. The current tables are in `economy.README.md` §2; R-1 below is the superseded first curve.

| ID | Requirement |
| --- | --- |
| R-1 | **Crystal Mine (curve "M")**. Output per tick (2 s): 2, 3, 5, 8, 13, 20, 32, 50, 80, 128, 200. Cost: 16, 30, **65**, 100, 180, 320, 580, 1050, 1900, 3400, 6100. Payback rises from 60 s (Lv 2) to ~170 s (Lv 11). *Implemented with Lv 3 = 65 instead of the first draft's 55: 55 would pay back in 55 s, faster than Lv 2 (60 s), and break A-1.* |
| R-2 | **Wall**: cost ×1.35 per level, HP ×1.25 (250 at Lv 1), max Lv 12 (rebalance 2026-12-02; was ×1.6 / ×1.2 / 20). No shield without research (§5). |
| R-3 | **Tower**: cost ×1.35, **each level +20 % damage**, max Lv 12 (rebalance 2026-12-02; was ×1.6 / +15 % / 20) (multiplicative, `tower_damage_growth`). The four stat picks are removed. |
| R-4 | **Heal Tower**: cost ×1.35, **each level +20 % heal**, max Lv 12 (rebalance 2026-12-02), **one target** per pulse (focus first, else the nearest). The two heal picks and the extra targets at Lv 10 / 18 are removed. |
| R-5 | **Hunter base Health 160** (today 100), so one Lv 1 Tower needs ≥ 12 s to kill a fresh Hunter. |
| R-6 | Tower and Heal Tower get a plain **Upgrade** button: `[T]` and `[H]`, like Wall `[W]` and Mine `[C]`. |

**Status (step 4, 2026-12-01):** R-1 … R-6 implemented (`balance/buildings/*.tres`, `Building`, `BuildingDef`, `ConstructionManager.request_upgrade(name)`, BuildingPanel `UPGRADE_HOTKEYS`). Until the "wall_shield" research is wired (step 6) every Wall has 0 shield. Acceptance in `tests/balance/balance_curve_report`: A-1 (payback 60 → 169 s) and A-3 (a fresh Hunter dies after 13.0 s under one Lv 1 Tower; breaking the Lv 1 Wall + Tower would take him 19.2 s).

## 5. Research Center (WP-27)

### 5.1 Building

| ID | Requirement |
| --- | --- |
| F-1 | New structure **Research Center**: 2 × 2, **one per player**, build key **`R`**. |
| F-2 | 3 levels: cost 800 / 4000 / 15000 (×10 since 2026-12-02), HP 400 / 700 / 1100, build time 12 / 20 / 30 s. Each level opens one research **tier**. |
| F-3 | Research belongs to the **player** (`GameManager.players[peer]["research"]`, replicated). It survives the center's destruction. |
| F-4 | One research at a time per center, with a visible countdown. Destruction cancels a running research and refunds **50 %**. |
| F-5 | Host validates every start: owner, tier, requirement, max level, Crystals. |

### 5.2 Research (3 tabs)

**Tower** (specialization, chosen once per Tower, free after the research, never switched):

| Research | Tier | Lv 1 / 2 / 3 | Cost (Crystals) | Time |
| --- | --- | --- | --- | --- |
| Focus | 1 | Damage rises +10 / 12.5 / 15 % per second on the same Hunter, up to +50 / 75 / 100 % | 600 / 1500 / 3500 | 20 / 35 / 50 s |
| Frost | 1 | Hits slow movement and attacks by 20 / 30 / 40 % for 2 s | 600 / 1500 / 3500 | 20 / 35 / 50 s |
| Wound | 2 | Hits cut regeneration and lifesteal by 40 / 60 / 80 % for 3 s | 1500 / 3500 / 8000 | 30 / 45 / 60 s |
| Warden | 2 | Range +25 / 40 / 60 % | 1500 / 3500 / 8000 | 30 / 45 / 60 s |

**Base:**

| Research | Tier | Lv 1 / 2 / 3 | Cost | Time |
| --- | --- | --- | --- | --- |
| Wall Shield | 2 | Walls get a recharging shield of 20 / 35 / 50 % of their max HP | 1500 / 3500 / 8000 | 30 / 45 / 60 s |
| Emergency Heal | 2 | Heal Tower heals 20 / 30 / 40 % of max HP at once when a structure falls below 35 %; 15 s cooldown | 1500 / 3500 / 8000 | 30 / 45 / 60 s |
| Shield Restore | 3 (needs Wall Shield) | Heal Tower also refills shields: 50 / 100 % of the heal (2 levels) | 4000 / 9000 | 45 / 60 s |
| Repair Efficiency | 1 | Runner repair +25 / 50 / 75 % | 600 / 1500 / 3500 | 20 / 35 / 50 s |

**Character** (the Runner's own unit):

| Research | Tier | Lv 1 / 2 / 3 | Cost | Time |
| --- | --- | --- | --- | --- |
| Toughness | 1 | +25 / 50 / 75 Health | 600 / 1500 / 3500 | 20 / 35 / 50 s |
| First Aid | 1 | Regeneration 2 / 4 / 6 HP/s, starting 5 s after the last hit | 600 / 1500 / 3500 | 20 / 35 / 50 s |
| Light Feet | 2 | +6 / 10 / 15 % movement speed, **only while no Hunter is within 600 px** | 1500 / 3500 / 8000 | 30 / 45 / 60 s |
| Dodge Roll | 2 | Active skill: short dash; cooldown 20 / 16 / 12 s | 1500 / 3500 / 8000 | 30 / 45 / 60 s |

| ID | Requirement |
| --- | --- |
| F-6 | **No permanent Runner speed above the Hunter:** Light Feet switches off near a Hunter; escape comes from Dodge Roll (cooldown). |
| F-7 | Frost and Wound are timed status effects on the Hunter (host-side), refreshed by every hit and **visible** to every player (tint on the Hunter). |
| F-8 | Focus resets when the Tower switches target or loses it. |
| F-9 | A researched effect applies at once to every existing structure / the unit of that player (e.g. shields appear on existing Walls). |

## 6. UI: upgrade cards in the existing design

The existing `StatUpgradeCard` (WP-22, CP-36) is used for **every** upgrade choice. Its look stays:
- Large icon, name, big bonus line, a smaller line underneath, footer with cost and/or `Lv N`
- State shown by the border / background colour only; the card prints no category or rarity text

| ID | Requirement |
| --- | --- |
| U-1 | **Skill points (Hunter):** the existing level-up popup `HunterUpgradePanel` (548 × 200, directly right of the selection panel) shows **compact cards** (124 × 146), one per skill Q / W / E / R; a card that cannot take a point right now is dimmed and says why. Each card shows: skill icon, name, the improvement as the big line (e.g. `−4 s` cooldown, `+0.5 s`), and `[1] Rank 2 → 3` as the small line (keys 1–4 = Q/W/E/R while the popup is open). Unspent points stay; the popup comes back. |
| U-2 | Card colour per skill instead of rarity: Q blue, W green, E orange, R violet (the existing rarity palette). |
| U-3 | **Item Shop:** full-size cards like today; footer = price (green / red) + `Lv N`. |
| U-4 | **Research Center:** a panel like the Item Shop, opened while the own center is selected. Contents: tabs Tower / Base / Character, full-size cards, footer = price + `Lv N`. Locked cards are dimmed (`disabled`) with a short reason as tooltip, e.g. "Needs Research Center Lv 2". The running research shows its progress on its card. |
| U-5 | **Tower specialization:** in the building panel, four `[1]`–`[4]` buttons (existing pick grid) while the Tower has none. A specialization that is not researched yet is disabled. |
| U-6 | Skill bar in the selection panel: Q/W/E/R slots (the existing Seek slot extended), rank pips, cooldown as a greyed clock sweep (`docs/guidelines/guidelines.md`). Built: `HunterSkillBar` (2 × 2 grid of 70 px `SkillSlotButton`s in the 150 × 150 `SkillSlot`): key badge, grey icon while unlearned, dark sweep clockwise from 12 o'clock, seconds in the middle (effect time in the skill colour while it runs, else cooldown), accent frame while active, click = cast. |
| U-7 | The StatUpgradeCard gets a generic entry (icon, name, big line, small line) next to the stat setter, without changing its look. |

## 7. Controls

| Key | Who | Action |
| --- | --- | --- |
| Q / W / E / R | Hunter | Cast the skill in that slot (default Seek / Sprint / Breaker / Frenzy; picked from the pool, §3.2) |
| 1 / 2 / 3 / 4 | Hunter, level-up popup open | Spend a skill point on Q / W / E / R (or click the card). Not Ctrl + key: Ctrl is the chain modifier. Not Alt + key: in the browser Alt+E / Alt+F open the browser menu. |
| R | Runner, build mode | Place a Research Center |
| 1–4 | Runner, Tower selected | Pick the specialization |
| Space | Runner | Dodge Roll (when researched) |

`A` (attack-move), `F` (camera), `D` / `N` (destroy) and the Runner build keys stay unchanged.

## 8. Balance model and acceptance

The model is in the session notes of 2026-11-30. Acceptance checks become deterministic tests (§9) reading the real `.tres` files.

| ID | Check |
| --- | --- |
| A-1 | Mine payback rises with every level. |
| A-2 | A farming Hunter (60 % of the time on structures) reaches Lv 6 after ≥ 4 min and Lv 16 after ≥ 15 min. |
| A-3 | A fresh Hunter under one Lv 1 Tower lives ≥ 12 s. A fresh Hunter who keeps attacking a Lv 1 Wall covered by a Lv 1 Tower dies before he has broken through and destroyed the Tower. |
| A-4 | After 10 min: Hunter Crystals (farming) and one Runner's defense budget (50 % into the Mine, curve "M") are within a factor of 1.5 of each other. |
| A-5 | The Runner's speed with Light Feet never exceeds the Hunter's base speed while a Hunter is within 600 px. |

## 9. Implementation plan

Every step ends with a green `integration_test.cmd` and a short update before the next one starts.

| Step | Package | Content | Tests |
| --- | --- | --- | --- |
| 0 | — | Park the paused WP-27 draft (git stash) → baseline green again | Existing suite |
| 1 | WP-32 A/B | XP rates, XP curve, max level 18, base-stat growth, skill points, skills Q/W/E/R (logic), host RPCs | `hunter_skills_test`, adjusted XP / stats tests |
| 2 | WP-32 UI | Level-up popup with skill cards, skill bar with ranks + cooldown, keys 1–4, generic card entry | `stat_upgrade_card_test`, `hunter_skill_bar_test`, HUD layout test |
| 3 | WP-32 C | Shop with 6 items × 3 levels, "damage against structures" modifier | Shop buy / sell test, `test_wp23_balance` updated |
| 4 | WP-33 | Restore the draft; Runner curves (Mine "M", Wall, Tower, Heal Tower), picks removed, Tower damage per level, Heal Tower single target, Upgrade `[T]` / `[H]` | `balance_curve_report` (A-1, A-3), adjusted Tower / Heal Tower tests |
| 5 | WP-27 A/B | Research Center building + research system (tiers, timer, cancel + refund, one per player) | `research_test` |
| 6 | WP-27 C | Research effects: Focus, Frost, Wound, Warden, Wall Shield, Emergency Heal, Shield Restore, Repair Efficiency, Toughness, First Aid, Light Feet, Dodge Roll | Effect tests per research |
| 7 | WP-27 D | Research panel (cards, tabs), specialization buttons, Hunter status tint | Panel test, HUD layout test |
| 8 | — | Docs (economy, stats, controls, construction, research), CP-45 / CP-50 / CP-51, full run incl. smoke test + web export | `integration_test.cmd` full |

**Limits of the validation:** `tools/validate.py` covers the framework and the exports only. Node is missing on this machine, so the Partybox browser run cannot run here. Multiplayer is covered by `scripts/test/smoke_test.ps1` (host + 3 bots). Game feel and balance need a real playtest.
