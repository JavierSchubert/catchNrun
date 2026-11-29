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
starting_crystals = 20
```

The numbers in this document mirror the balance resources; when they disagree, the resources win:

- `balance/rules/economy.tres` — match-wide values (starting Crystals, Hunter damage income).
- `balance/buildings/crystal_mine.tres`, `balance/buildings/wall.tres`, `balance/buildings/tower.tres`, `balance/buildings/heal_tower.tres` — per-structure cost, HP, build time, and level data.

## 2. Runner Crystal Economy

### 2.1. Crystal Mines and Structure Baseline

Crystal Mines periodically generate Crystals for the owning Runner.

The generation interval is configurable (`mine_interval` in `balance/buildings/crystal_mine.tres`):

```text
mine_interval = 2.0 seconds
```

A level 1 mine produces 2 Crystals per tick. Output doubles with each level and stops at level 11, the mine's maximum level:

| Mine Level | Crystals / Tick |
| ---: | ---: |
| 1 | 2 |
| 2 | 4 |
| 3 | 8 |
| 4 | 16 |
| 5 | 32 |
| 6 | 64 |
| 7 | 128 |
| 8 | 256 |
| 9 | 512 |
| 10 | 1024 |
| 11 | 2048 |

Conceptually:

```text
crystals_per_tick = min(mine_base_output * 2^(mine_level - 1), mine_max_output)
                  = min(2 * 2^(mine_level - 1), 2048)
```

A mine keeps producing while it is being upgraded.

Structure costs grow by the same factor for every type. The cost of a level is paid both to build level 1 and to upgrade into each later level:

```text
cost(level) = base_cost * cost_growth^(level - 1)
```

| Structure | Level 1 cost | `cost_growth` | Max level |
| --- | ---: | ---: | ---: |
| Crystal Mine | 16 | ×1.8 | 11 |
| Wall | 8 | ×1.8 | 20 |
| Tower | 24 | ×1.8 | 20 |
| Heal Tower | 30 | ×1.8 | 20 |

Upgrade-specific rules:

- **Wall** — from level 15 (`shield_unlock_level`) the wall carries a recharging shield in front of its HP: 900 at level 15, ×1.18 per level above it. The shield absorbs damage first, waits 6 s after the last hit, then refills 5 % of its maximum per second. Repair (Runner skill) restores HP only.
- **Tower** — every upgrade grants one stat pick out of four paths: Damage (+10 % ranged damage), Attack Speed (+10 %), Crit (+5 percentage points chance and +0.10 multiplier, flat), Range (+10 %). Percentage picks on the same path sum rather than compound.
- **Heal Tower** (WP-24, placeholder balance) — like the Tower, every upgrade grants exactly one pick out of two `HealPath`s: Amount (+20 % of the base heal per pulse) or Frequency (+20 % pulse rate, `interval = heal_interval / (1 + 0.2 × picks)`); picks sum rather than compound, and the level-up alone only raises HP / cost / build time. Pulses heal the nearest damaged own structure (Walls, Towers, Mines, other Heal Towers; 2 targets from Lv 10, 3 from Lv 18; RMB sets a focus — `construction.README.md` §5.1) within 220 px for 6 HP every 1.0 s at no picks (= 6 HP/s; `heal_amount`, `heal_interval`, `heal_amount_per_pick`, `heal_frequency_per_pick`, `heal_radius`); several Heal Towers stack. HP only, never the shield (`construction.README.md` §5.1).

Balance values must not be embedded into UI logic.

### 2.2. Runner Spending

Runner Crystals can be spent on:

- Crystal Mine upgrades.
- Walls.
- Wall upgrades.
- Towers.
- Tower upgrades.
- Future Runner structures or improvements.

This creates a trade-off between economy and immediate defense.

## 3. Hunter Crystal Economy

### 3.1. Damage-Based Income

The Hunter earns Crystals by dealing damage to valid Runner targets.

Current balance (`balance/rules/economy.tres`):

```text
hunter_crystals_per_damage = 0.2
```

Conceptually:

```text
crystals_earned = damage_applied * hunter_crystals_per_damage
```

`damage_applied` is what the hit actually removed (overkill does not pay). Against a shielded wall, damage absorbed by the shield counts as applied. The conversion lives in `GameManager.award_damage_crystals()`, never at the combat call site.

Valid damage targets include:

- Runners.
- Walls.
- Towers.
- Crystal Mines.
- Other valid Runner structures.

The conversion factor must remain configurable because damage-based progression can create a strong snowball effect.

### 3.2. Passive Hunter Income

The Hunter additionally receives passive Crystal income associated with the central Hunter Shop / base.

This income must be lower than a developed Runner Crystal Mine economy so that active combat remains the Hunter's primary progression source.

Both values are configurable:

```text
hunter_passive_crystal_income
hunter_passive_income_interval
```

Not implemented yet.

## 4. Hunter Shop and Spending

A neutral **Item Shop** sits at map center (`ItemShop`, art `assets/sprites/buildings/shop_128/shop_128.png`). Hunters and Runners open it with RMB in range. v1 sells **Hunter-only** stat upgrades for Crystals; Runners can open the UI but see an empty buy list.

Purchases apply `StatModifier`s via `ShopCatalog` (`src/shop/shop_catalog.gd`). Bought items appear in an inventory grid and can be sold back.

### 4.1. Price scaling and item levels (WP-23)

Every copy of an item that the Hunter already owns raises the price of the next one:

```text
level          = ShopCatalog.level_of(shop_inventory, id)     # copies already owned
next price     = ShopCatalog.cost_for(entry, level) = round(cost * cost_growth^level)
sell refund    = ShopCatalog.refund_for(entry, level) = cost_for(entry, level - 1)
```

`cost_growth` is a per-item field in `ShopCatalog.ITEMS` (default `1.35`, `ShopCatalog.DEFAULT_COST_GROWTH`). The host charges the scaled price in `Unit._server_shop_buy`. The client only displays it. Selling refunds the price that was paid for the **last** level, so buying and then selling an item is always Crystal-neutral.

| Item | Bonus | Lv 0 → 1 | Lv 1 → 2 | Lv 2 → 3 | Lv 3 → 4 | Lv 4 → 5 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `shop_max_health` | +25 Health | 40 | 54 | 73 | 98 | 133 |
| `shop_hp_regen` | +1 HP Regen | 35 | 47 | 64 | 86 | 116 |
| `shop_defense` | +4 Defense | 35 | 47 | 64 | 86 | 116 |
| `shop_move` | +5% Movement Speed | 45 | 61 | 82 | 111 | 149 |
| `shop_melee` | +8% Damage | 50 | 68 | 91 | 123 | 166 |
| `shop_attack_speed` | +6% Attack Speed | 45 | 61 | 82 | 111 | 149 |
| `shop_crit` | +3% Crit Chance | 40 | 54 | 73 | 98 | 133 |
| `shop_lifesteal` | +3% Lifesteal Chance | 40 | 54 | 73 | 98 | 133 |

The shop's buy cards show the next price and the current level (`Lv N`) of each item.

Crystal costs in the shop (and elsewhere) use the painted currency icon `crystal_currency_128.png` via `BuildingIcons.crystal_icon()`.

Conceptually:

```text
RMB Item Shop (in range)
-> Shop UI (Upgrades / Inventory)
-> Buy: spend Crystals → StatModifier + inventory slot
-> Sell: remove modifier → refund the last level's price
-> Leave / Esc / RMB closes
```

The shop must use the Stats system instead of implementing separate stat calculations. XP level-up rewards remain separate.

## 5. Economy Configuration

Economy balance data should be configurable and centralized.

Where each value lives:

```text
balance/rules/economy.tres starting_crystals, hunter_crystals_per_damage
balance/buildings/<name>.tres base_cost, cost_growth, max_level, base_hp, hp_growth,
                        base_build_seconds, build_time_growth, max_build_seconds,
                        mine_base_output, mine_interval, mine_max_output (mine),
                        shield_* (wall), tower_* + tower_base_stats (tower),
                        heal_radius, heal_amount, heal_interval,
                        heal_amount_per_pick, heal_frequency_per_pick (heal tower)
shop_catalog.gd ITEMS   shop item cost + cost_growth (per item, default 1.35)
not implemented yet     hunter_passive_crystal_income, hunter_passive_income_interval
```

UI components display economy values but do not own or calculate the economy rules.
