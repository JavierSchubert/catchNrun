# Economy

## 1. Overview

Crystals are the primary resource for both teams, but each team generates and spends them differently.

```text
Runner Economy
-> Crystal Mines
-> Economy / Structure Upgrades
-> Defensive Construction

Hunter Economy
-> Damage Dealt
-> Lower Passive Income
-> Hunter Stat / Item Upgrades
```

Every player starts a match with:

```text
runner_starting_crystals = 200   # every Runner
hunter_starting_crystals = 0     # the Hunter earns by dealing damage
```

The numbers in this document mirror the balance resources; when they disagree, the resources win:

- `balance/rules/economy.tres` — match-wide values (Runner / Hunter starting Crystals, Hunter damage income).
- `balance/buildings/crystal_mine.tres`, `balance/buildings/wall.tres`, `balance/buildings/tower.tres`, `balance/buildings/heal_tower.tres` — per-structure cost, HP, build time, and level data.

## 2. Runner Crystal Economy

### 2.1. Crystal Mines and Structure Baseline

Crystal Mines periodically generate Crystals for the owning Runner.

The generation interval is configurable (`mine_interval` in `balance/buildings/crystal_mine.tres`):

```text
mine_interval = 2.0 seconds
```

**Rebalance 2026-12-02** (user decision): all Crystal numbers ×10 (bigger numbers for both sides), the Mine peaks at 270 Crystals/s instead of 100, and maxing it takes 15–20 min when ~30 % of the income goes into other buildings (≥ 12 min even all-in; `balance_curve_report` E-1). Data: `mine_output_per_level` / `cost_per_level` in `balance/buildings/crystal_mine.tres`. Every level costs more per extra Crystal than the one before, so the payback (cost ÷ extra income) rises at every level — from 70 s to 400 s — and a big Mine stays a long-term investment, not a snowball:

| Mine Level | Crystals / Tick | Crystals / s | Cost into the level | Payback of the upgrade |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 20 | 10 | 160 | — |
| 2 | 30 | 15 | 350 | 70 s |
| 3 | 45 | 22.5 | 710 | 95 s |
| 4 | 65 | 32.5 | 1200 | 120 s |
| 5 | 90 | 45 | 1900 | 152 s |
| 6 | 125 | 62.5 | 3200 | 183 s |
| 7 | 170 | 85 | 4800 | 213 s |
| 8 | 230 | 115 | 7600 | 253 s |
| 9 | 310 | 155 | 12000 | 300 s |
| 10 | 410 | 205 | 18000 | 360 s |
| 11 | 540 | 270 | 26000 | 400 s |

```text
crystals_per_tick = mine_output_per_level[level - 1]        # fallback: base * mine_output_growth^(level - 1)
payback(level)    = cost(level) / ((output(level) - output(level - 1)) / mine_interval)
```

The balance report `tests/balance/balance_curve_report` (run by hand, never a gate) checks that the payback rises at every level (Lastenheft A-1) and the 15–20 min timeline (E-1, greedy model, build times ignored). A mine keeps producing while it is being upgraded.

The cost of a level is paid both to build level 1 and to upgrade into each later level. The per-level tables follow these growth factors (rounded to readable numbers):

```text
cost(level) = cost_per_level[level - 1]                     # ≈ base_cost * cost_growth^(level - 1)
```

| Structure | Level 1 cost | `cost_growth` | Max level |
| --- | ---: | ---: | ---: |
| Crystal Mine | 160 | table above | 11 |
| Wall | 80 | ×1.35 | 12 |
| Tower | 240 | ×1.35 | 12 |
| Heal Tower | 300 | ×1.35 | 12 |
| Research Center | 800 | 800 / 4000 / 15000 | 3 |

Why ×1.35 and max level 12 (2026-12-02): with ×1.6 per level but only +15–20 % value, Lv 20 was unreachable (Wall 161k, Tower 484k Crystals in total) and upgrading was 10–30× worse than spamming Lv 1 buildings. Now Lv 12 costs in total 8,130 (Wall), 24,435 (Tower) and 30,535 (Heal Tower), i.e. 30–113 s of a max-level Mine (E-2), and each level is worth more: Wall HP ×1.25 (before the toughness of §2.6), Tower damage ×1.3, Heal ×1.2 per level. Upgrading stays less efficient per Crystal than building new — the price of space (plateaus, ramp gates).

Upgrade-specific rules (WP-33; every kind upgrades with a plain **Upgrade** button, its build key `W` / `T` / `C` / `H` — the Tower / Heal Tower stat picks are gone):

- **Wall** — HP table from 300 (Lv 1) to 117,500 (Lv 12), see §2.6. **No shield** without the Runner's "Wall Shield" research (WP-27, `docs/progression_rework.README.md` §5); the old level-15 shield is removed. When a shield exists it absorbs damage first, waits `shield_recharge_delay` (6 s) after the last hit, then refills `shield_recharge_per_second` (5 %) of its maximum per second. Repair (Runner skill) restores HP only.
- **Tower** — each level multiplies the ranged damage by `tower_damage_growth` (×1.3 since 2026-12-27, compounding: Lv 3 = ×1.69, Lv 12 ≈ ×18); attack speed, range and crit stay at `tower_base_stats`. HP table see §2.6.
- **Heal Tower** — each level multiplies the heal per pulse by `heal_amount_growth` (×1.2, compounding); the interval stays `heal_interval` (1 s). Every pulse heals **one** damaged own structure (Walls, Towers, Mines, other Heal Towers) within `heal_radius` (220 px): the focus set with RMB first, else the nearest (`construction.README.md` §5.1). 6 HP per pulse at Lv 1, times the toughness of the healed structure (§2.6); several Heal Towers stack. HP only, never the shield.

Balance values must not be embedded into UI logic.

### 2.2. Crystal Extractors

More income after the one Crystal Mine (user request 2026-12-26): slim pumps on **one cell**, unlocked tier by tier with the research **Crystal Extractors** (`research.README.md` §6). Another structure than the Mine: each one is bought at a fixed tier, placed once and **never upgraded**; replacing a small one means demolishing it. A player may own **4** at a time, all tiers together. Data: `balance/buildings/crystal_extractor.tres` (levels = tiers).

| Tier | Crystals / tick (2 s) | × | Crystals / s | Price | HP | Pays back after | Research | Research Center |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | +32 | 1 | 16 | 4800 | 300 | 300 s | 2500 | Lv 2 |
| 2 | +64 | 2 | 32 | 10500 | 450 | 328 s | 5000 | Lv 2 |
| 3 | +128 | 4 | 64 | 24000 | 700 | 375 s | 10000 | Lv 2 |
| 4 | +256 | 8 | 128 | 54000 | 1000 | 422 s | 20000 | Lv 3 |
| 5 | +512 | 16 | 256 | 120000 | 1400 | 469 s | 40000 | Lv 3 |
| 6 | +640 | 20 | 320 | 165000 | 1900 | 516 s | 60000 | Lv 3 |

- Payback rises with the tier and starts where the Mine's Lv 9 ends, so upgrading the Mine comes first (report X-1).
- A Hunter who destroys one gets the usual bounty (§3.2), but only half its price counts (`extractor_bounty_weight`): the top tiers cost more than his whole shop.
- Code: the tier is part of the building key (`crystal_extractor_3`: `ConstructionManager.extractor_key` / `base_key` / `level_for` / `placement_cost`), so build orders and requests carry it. The host checks research and limit (`is_researched`, `limit_for`). Income: `BuildingDef.income_for_level` / `income_interval`, shared with the Mine.

### 2.3. Minerals

Second currency of the Runners (`GameManager.players[peer]["minerals"]`), needed for the high structure levels (`construction.README.md` §7.1). Runners have to leave the base for it.

- **Unlock:** the research Mineral Mining (Base tab), itself locked until 2 research levels are finished. Its level sets the load: 2 / 3 / 4 Minerals.
- **Deposits:** violet crystal outcrops in the lowland (`MineralField`, `src/economy/minerals/`). The Volcano map marks 8 places (`Deposits/Deposit*`), 4 of them hold 1000 Minerals at a time; bigger maps have more of both (`maps.README.md`), and on the winter map the deposits are presents. A dry one comes back at another free place after 45 s. They show in the world and on the minimap once seen.
- **Digging:** right-click a deposit. The Runner walks there and digs one load every 4 s, until the deposit is dry. Any other command or any damage stops it. Rules: `MineralMining`; host tick: `Unit.server_mine_tick`.
- The Minerals go to the Runner who dug them. `GameManager.try_spend(peer, crystals, minerals)` takes both prices or nothing.

### 2.4. Collectors

Late-game help (user requests 2026-12-26 and 2026-12-27): a **Collector Hub** (2 × 2, 10000 Crystals, 600 HP) builds drones that fetch Minerals, so its owner no longer has to leave the base. Research **Mineral Collectors** (Research Center Lv 3, needs Mineral Mining); its level is the number of Hubs a player may own (1 / 2 / 3). Data: `collector_*` in `balance/buildings/collector_hub.tres`.

- **Building drones:** select the Hub, `V`: 1000 Crystals, 12 s each, one after the other; at most 3 per finished Hub. Code: `DroneFactory` (part of the Hub), order: `ConstructionManager.request_drone`.
- **Working:** without an order a drone flies to the nearest deposit (walls and ledges do not stop it), digs 6 s, brings 4 Minerals to the nearest Hub at 150 px/s, and starts again. Several drones pick different deposits. Digging yourself stays faster: a load of 2–4 every 4 s without the flight. Code: `CollectorDrone` (`src/economy/minerals/`).
- **Orders:** a drone is selected like a unit; a double click or a drag takes several. Right-click a deposit = dig there from now on, an own Hub = bring the load home, anywhere else = fly there and wait. The minimap works too. A drone has a small sight of its own (260 px).
- **Hunter:** he sees a drone only where he has sight. He attacks it like anything else: 120 HP, faster than it. He gets the usual Crystals per damage and 400 for the kill, and the load is lost. A drone survives the loss of its Hub, but needs another one to unload.

### 2.5. Runner Spending

Runner Crystals can be spent on:

- Crystal Mine upgrades.
- Walls.
- Wall upgrades.
- Towers.
- Tower upgrades.
- Research, Crystal Extractors and Collector Hubs.

This creates a trade-off between economy and immediate defense.

### 2.6. Late structure HP (2026-12-27)

The late Hunter hits up to about 100× harder than the first one (§4.1), so the HP of every structure grows with him. `hp_per_level` holds the real HP:

| Level | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Wall | 300 | 435 | 765 | 1350 | 2350 | 4100 | 7200 | 12500 | 22000 | 38000 | 68000 | 117500 |
| Tower | 50 | 105 | 775 | 1250 | 2000 | 3250 | 5250 | 8450 | 13500 | 21500 | 34500 | 56500 |
| Heal Tower | 300 | 485 | 775 | 1250 | 2000 | 3250 | 5250 | 8450 | 13500 | 21500 | 34500 | 56500 |
| Crystal Mine | 150 | 265 | 460 | 805 | 1400 | 2450 | 4300 | 7550 | 13000 | 23000 | 40500 | — |

Research Center 400 / 2800 / 17500, Extractor tiers 300 … 47000, Collector Hub 6000.

```text
toughness(level) = toughness * toughness_growth^(level - 1)   # BuildingDef; Wall / Tower / Heal Tower / Mine x1.4 per level
Hunter Crystals and XP for damage on a structure  ÷ toughness
Repair, Heal Tower pulses, Shield Restore         × toughness
```

So a tougher Wall neither pays the Hunter more than before nor takes longer to repair. Change `hp_per_level` and `toughness_growth` together.

## 3. Hunter Crystal Economy

### 3.1. Damage-Based Income

The Hunter earns Crystals by dealing damage to valid Runner targets.

Current balance (`balance/rules/economy.tres`):

```text
hunter_crystals_per_damage = 1.0          # 0.05 until 2026-12-02 (x10 numbers, x2 Hunter income);
                                          # by accident 0.2 from 2026-12-04 to 2026-12-26
```

Conceptually:

```text
crystals_earned = damage_applied / toughness(structure level) * hunter_crystals_per_damage * plunder_multiplier
```

`damage_applied` is what the hit actually removed (overkill does not pay). Against a shielded wall, damage absorbed by the shield counts as applied. The conversion lives in `GameManager.award_damage_crystals()`, never at the combat call site. `plunder_multiplier` is 1, or ×2 … ×3 while the Hunter's Plunder skill runs (WP-32).

The farmed Crystals get **no number in the world** (it would crowd the fight). Instead the top resource bar shows the Hunter's **farm rate** next to his balance, the same `+X/s` line a Runner sees for his Mines: Crystals from his hits over the last 5 s (`Unit.FARM_RATE_WINDOW`) divided by 5, host-computed and replicated (`Unit.farm_rate`). It appears while he farms (Plunder visibly raises it) and fades a few seconds after the last hit; the tooltip splits Mines and hits. Shop refunds do not count as income. Steady farming at the start reads about +28/s (22.5 damage every 0.8 s × 1.0).

Valid damage targets include:

- Runners.
- Walls.
- Towers.
- Crystal Mines.
- Other valid Runner structures.

The conversion factor must remain configurable because damage-based progression can create a strong snowball effect.

A **Catcher** (`gameplay.README.md` §3.4) earns `catcher_income_share` of this and of the structure bounty for himself.

### 3.2. Structure Bounty (WP-32 H-22)

When the Hunter **destroys** a structure he gets a fixed base plus a share of everything its owner put into it, on top of the per-damage Crystals (raised 2026-12-01 from 20 % without base, so that actually destroying something feels worth it — also early, when a Lv 1 Wall paid only 2):

```text
bounty = round(hunter_structure_bounty_base + invested * hunter_structure_bounty_share)   # 150 + 0.3 x invested
invested = sum(cost_for_level(1 .. level))                    # + the running upgrade, already paid
```

| Destroyed | Invested | Bounty |
| --- | ---: | ---: |
| Wall Lv 1 | 80 | 174 |
| Tower Lv 1 | 240 | 222 |
| Wall Lv 10 | 4380 | 1464 |
| Tower Lv 10 | 13085 | 4076 |
| Crystal Mine Lv 8 | 19920 | 6126 |
| Crystal Mine Lv 11 | 75920 | 22926 |

Side effect of the base: a Lv 1 Wall now pays the Hunter more (174) than it cost its owner (80), so spamming cheap Walls as blockers feeds the Hunter. Intended: blockers should cost something.

- **Paid once per structure**, by the host (`GameManager.award_structure_bounty`, rate in `balance/rules/economy.tres`). Repair, Heal Towers and shields only delay the kill; healed HP never creates extra bounty. That is why the bounty is paid on destruction and not per point of damage, where a repaired wall could be farmed forever.
- **No denying**: a structure its owner demolishes (`D`) within `bounty_deny_window` (10 s) after a Hunter hit still pays that Hunter (`Building.server_demolish`).
- **Display**: the Hunter's own top resource bar pops the amount once in gold next to his balance (`ResourceBar.show_bounty`, routed to his machine by `GameManager.bounty_route` / `_rpc_bounty_paid`). No number in the world.
- Why: the Hunter's income grows with what the Runners invest (also with later income sources), and a big Mine becomes a target worth defending. Model (2026-11-30): roughly 1 : 2 to 1 : 3 against one Runner over a whole match instead of 1 : 30 with the flat rate alone.

### 3.3. Passive Hunter Income

The Hunter additionally receives passive Crystal income associated with the central Hunter Shop / base.

This income must be lower than a developed Runner Crystal Mine economy so that active combat remains the Hunter's primary progression source.

Both values are configurable:

```text
hunter_passive_crystal_income
hunter_passive_income_interval
```

Not implemented yet.

## 4. Hunter Shop and Spending

A neutral **Item Shop** sits at map center (`ItemShop`, 3D model `item_shop`). Hunters and Runners open it with RMB; from afar the unit walks there first (`controls.README.md` §1.5.1). v1 sells **Hunter-only** stat upgrades for Crystals; Runners can open the UI but see an empty buy list.

Purchases apply `StatModifier`s via `ShopCatalog` (`src/shop/shop_catalog.gd`). Bought items go into the Hunter's inventory and can be sold back.

**Inventory (2026-12-27):** the Hunter has **six slots** (`slots` in `balance/shop/hunter_shop.tres`) for nine items, so he has to choose. An item takes one slot, whatever its level. With every slot taken the shop only sells further levels of what he owns; selling a whole item frees its slot. The slots are always visible left of the selection panel (`ui/hud/hunter_inventory_panel.gd`), also away from the shop. While the shop is open a click on a slot sells the last level, `Shift` + click the whole item. The host checks slots and distance (`ShopCatalog.has_room`, `Unit._at_a_shop`).

### 4.1. Items and levels (WP-32 H-15, replaces the WP-23 stackable items)

Nine distinct items with **ten levels** each. Every level adds a bonus for its own price; most bonuses grow from level to level, so the last levels are the big ones:

```text
level          = ShopCatalog.level_of(shop_inventory, id)     # levels (copies) already owned
next price     = ShopCatalog.cost_for(entry, level) = level_costs[level]
top level      = ShopCatalog.is_max_level(entry, level)       # level >= max_level
sell refund    = ShopCatalog.refund_for(entry, level) = cost_for(entry, level - 1)
whole item     = ShopCatalog.refund_all(entry, level)
bonus of Lv L  = value * value_growth^(L - 1), rounded       # ShopCatalog.bonuses(entry, L - 1)
```

Data: `balance/shop/items/<id>.tres` (`ShopItemDef`: main bonus, optional second bonus, their growth, `max_level`, `level_costs`). An item without `level_costs` falls back to the WP-23 rule `cost_for(entry, level) = round(cost * cost_growth^level)`. The host checks the level cap and charges the price in `Unit._server_shop_buy`; the client only displays it. Selling removes the **last** level and refunds its price, so buying and then selling is always Crystal-neutral.

Every item has **10 levels**, and all items cost the same (user request 2026-12-27: cheaper again, first 250 … 11000):

| Level | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Crystals | 120 | 200 | 320 | 520 | 850 | 1350 | 2100 | 3200 | 4600 | 6800 |

| Item | Lv 1 | Lv 10 | All ten levels |
| --- | --- | --- | --- |
| `shop_blade` Blade | +10 % Damage | +106 % | +427 % |
| `shop_attack_speed` Swift Claws | +10 % Attack Speed | +182 % | +633 % |
| `shop_siege_hammer` Siege Hammer | +12 % Damage vs Structures (`STRUCTURE_DAMAGE`, only the Hunter's melee on a structure) | +72 % | +345 % |
| `shop_crit` Keen Eye | +5 % Crit Chance | +12 % | +81 % |
| `shop_executioner` Executioner | +15 % Crit Damage (base 150 %) | +35 % | +239 % |
| `shop_vitality` Vitality | +40 Health (arrives filled), +0.5 HP Regen | +826.5, +2.5 | +2792.5, +12.5 |
| `shop_armor` Armor | +8 Defense | +28 | +162 |
| `shop_bloodthirst` Bloodthirst | +5 % Lifesteal Chance, +2 Lifesteal Amount | +5 %, +4.5 | +50 %, +31.5 |
| `shop_boots` Boots | +3 % Movement Speed | +3 % | +30 % |

**Attack speed at the end:** Swift Claws at Lv 10 swing **×7.3** as fast (9.2 per second), with Frenzy Rank 3 (+200 %) **×9.3**. `AttackController` carries the rest of a frame over, so such rates are exact, and hits faster than four per second share one floating number (`Unit.HIT_NUMBER_GAP`).

The shop is a slim **left dock** (WP-41, like the League of Legends shop; `ui/hud/widgets/hud_dock.gd`). Buy rows (`ui/hud/widgets/upgrade_row.gd`, 340×48) show the item name, what the next level adds, the price (green / red) and the owned level (`Lv N / 10`); at the last level the row reads **Max** and is disabled. The Sell tab shows one row per item with its level and the refund for its last level.

Crystal costs in the shop (and elsewhere) use the painted currency icon `crystal_currency_128.png` via `BuildingIcons.crystal_icon()`.

Conceptually:

```text
RMB Item Shop (from afar: walk there first)
-> Shop UI (Buy / Sell)
-> Buy: spend Crystals → next item level (StatModifiers) + inventory entry
-> Sell: remove the last level's modifiers → refund that level's price
-> closes on any world click (RMB also moves / commands, LMB also selects), RMB on the dock,
   Esc, ×, or by walking out of the shop's reach
```

The shop must use the Stats system instead of implementing separate stat calculations. XP level-up rewards remain separate.

### 4.2. Income against prices (2026-12-27)

Model in `tests/balance/balance_curve_report` (H-1): one Runner who puts 30 % of his income into Walls and Towers and loses 60 % of it, a Hunter who hits something 35 % of the time and always buys the cheapest next level. A maxed item costs 20,060, six of them 120,360. In the model he owns about 24 levels after 5 min, 31 after 10 min and 48 of 60 after 30 min, and needs 3 s (early) to 14 s (late) for a Wall of the Runner's current level. Goals: first level within 3 min, every slot filled after 10 min, not everything after 30 min; 5× to 10× attack speed at the end (H-2). Run the report for the current numbers.

## 5. Economy Configuration

Economy balance data should be configurable and centralized.

Where each value lives:

```text
balance/rules/economy.tres runner_starting_crystals, hunter_starting_crystals,
                        runner_starting_minerals, mineral_dig_seconds, mineral_deposit_size,
                        mineral_deposit_count, mineral_respawn_seconds (defaults in economy_config.gd),
                        hunter_crystals_per_damage,
                        hunter_structure_bounty_share, bounty_deny_window
balance/buildings/<name>.tres cost_per_level / hp_per_level (+ base_cost, cost_growth,
                        base_hp, hp_growth fallback), toughness, toughness_growth, max_level,
                        minerals_per_level, upgrade_requirements,
                        base_build_seconds, build_time_growth, max_build_seconds,
                        mine_output_per_level, mine_interval (mine),
                        shield_recharge_* (wall, once researched),
                        tower_damage_growth + tower_base_stats (tower),
                        heal_radius, heal_amount, heal_interval, heal_amount_growth (heal tower)
balance/shop/items/<id>.tres  shop item bonuses and their growth, max_level, level_costs
balance/shop/hunter_shop.tres items on sale (order), inventory slots
not implemented yet     hunter_passive_crystal_income, hunter_passive_income_interval
```

UI components display economy values but do not own or calculate the economy rules.
