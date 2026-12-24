# Stats

## 1. Character Stats

Character stats define the numerical properties of a character, such as health, defense, movement speed, damage, critical hit chance, and lifesteal.

Stats may be modified by equipment, perks, buffs, and debuffs.

---

### 1.1. Stat Model

A character stat consists of the following components:

- **Base Value:** The default value of the stat.
- **Flat Modifier:** A fixed amount added to or subtracted from the base value.
- **Percentage Modifier:** A percentage-based increase or decrease applied after flat modifiers.
- **Final Value:** The resulting value after all modifiers have been applied.

The final value is calculated as:

```text
final_value = (base_value + flat_modifier) * (1 + percentage_modifier)
```

Percentage modifiers are represented as decimals:

```text
0.20 = +20%
-0.20 = -20%
0.50 = +50%
```

If a stat has no flat or percentage modifiers, those modifiers are `0`.

---

### 1.2. Modifier Calculation

Modifiers of the same type are added together before the final value is calculated.

For example, a character has:

```text
melee_damage.base_value = 10
```

The character receives the following modifiers:

- Sword: `+5 melee damage`
- Berserker Perk: `+20% melee damage`
- Ring: `+10% all damage`

The resulting modifiers are:

```text
flat_modifier = 5
percentage_modifier = 0.20 + 0.10
percentage_modifier = 0.30
```

The final melee damage is:

```text
(10 + 5) * (1 + 0.30) = 19.5
```

Modifiers that affect multiple stats, such as `all damage`, contribute to the modifier calculation of every supported target stat.

For example:

```text
+10% all damage
```

affects:

- `melee_damage`
- `ranged_damage`
- `magic_damage`

---

### 1.3. Supported Stats

The initial character stat system supports the following stats.

| Stat | Category | Example Base Value | Description |
| --- | --- | ---: | --- |
| `max_health` | Resource | 100 | Maximum amount of health |
| `health_regeneration` | Resource | 2.0 | Health restored per second (Hunter: only out of combat, i.e. `RoleConfig.regen_delay_after_damage` after the last damage taken **or dealt**; ×`RoleConfig.sanctuary_regen_multiplier` in the shop sanctuary, see below) |
| `defense` | Survivability | 20 | Reduces incoming damage with diminishing returns: `damage = raw * K / (K + defense)`, `K = 100` (§2.3) |
| `movement_speed` | Movement | 5.0 | Character movement speed |
| `melee_damage` | Damage | 10 | Damage dealt by melee attacks |
| `ranged_damage` | Damage | 10 | Damage dealt by ranged attacks |
| `magic_damage` | Damage | 10 | Damage dealt by magical attacks |
| `critical_chance` | Critical Hit | 0.20 | Probability that an attack becomes a critical hit |
| `critical_damage_multiplier` | Critical Hit | 1.50 | Damage multiplier applied to critical hits |
| `lifesteal_chance` | Lifesteal | 0.10 | Probability that lifesteal is triggered |
| `lifesteal_amount` | Lifesteal | 5 | Health restored when lifesteal is triggered |
| `attack_speed` | Attack | 1.25 | Attacks per second; the attack interval is `1 / attack_speed` |
| `attack_range` | Attack | 0 | Reach of an attack in pixels; read by Towers. Units ignore it and use `RoleConfig.attack_range` |
| `luck` | Progression | 0 | Unused since WP-32 (the random level-up cards are gone); kept because the enum is append-only |
| `structure_damage` | Attack | 0 | Extra melee damage against structures as a fraction (`0.2` = +20 %); only the Hunter's melee on a Building reads it (Siege Hammer, WP-32 H-16). Shown as a percentage |

All supported stats use the standard stat calculation unless explicitly documented otherwise.

`StatBlock.Stat` is **append-only**: its ordinals are serialized in `.tres` files, so a new stat goes at the end of the enum, never in between.

Towers use the same system: each Tower owns a `StatSheet` seeded from `tower_base_stats` in `balance/buildings/tower.tres`, and its upgrade picks are ordinary `StatModifier`s (`construction.README.md` §5). Only `RANGED_DAMAGE`, `ATTACK_SPEED`, `ATTACK_RANGE`, and the two crit stats affect a Tower; structure HP is not taken from `max_health` but from `BuildingDef.hp_for_level()`. Since WP-33 the per-level damage is one PERCENT `RANGED_DAMAGE` modifier, and the Warden specialization (WP-27) adds a PERCENT `ATTACK_RANGE` modifier.

Tower status effects on the Hunter (WP-27, `research.README.md`) are ordinary modifiers too: Frost adds PERCENT −x on `MOVEMENT_SPEED` and `ATTACK_SPEED`, Wound PERCENT −x on `HEALTH_REGENERATION` and `LIFESTEAL_CHANCE` (`source = "tower_status"`). Because percentages apply after flat bonuses, Wound also shrinks flat lifesteal from Frenzy or Bloodthirst. Every peer rebuilds them from the replicated timers, so the selection panel shows the slowed values.

Units currently read their real reach from `RoleConfig.attack_range` and report `attack_range = 0` through their sheet.

### 1.3.1. Player XP and levels (WP-14)

Units carry host-owned `level` and `xp` (replicated). Curve math lives in `XpProgress` (`src/progression/xp_progress.gd`):

```text
xp_to_next(level) = 200 * 1.2^(level - 1)        # balance/progression/xp_curve.tres, max level 18
xp per damage     = 1.0 against Runners, 0.15 against structures
```

> **WP-32 (current, docs/progression_rework.README.md §3):** levels grant fixed growth (+22 Health, +1.8 melee damage, +0.25 regeneration per level, `RoleConfig.*_per_level`) and **one skill point** each for the four skill slots Q / W / E / R (`HunterSkills`). The random reward cards, rarity and Luck described below (WP-14 / WP-22) are **removed**; the level-up popup now shows one compact card per skill slot. The Item Shop has six items with three levels each (`economy.README.md` §4.1). The bullets below are kept as history where they say otherwise.

- **Hunter:** gains XP for the melee damage he applies (rates above). Filling the portrait XP ring levels up; overflow XP carries into the next level; at the max level the ring stays full.
- **Hunter recovery (WP-39, 2026-12-02, current):**
  - Base regeneration **6.0** HP/s, **+0.5** per level (doubled from 3.0 / +0.25). Lv 1 goes from 0 to 160 HP in ~27 s.
  - **Sanctuary:** within `ItemShop.SANCTUARY_RADIUS` (300 px) of the Item Shop centre the final regeneration is multiplied by `RoleConfig.sanctuary_regen_multiplier` (**Hunter 10**, Runner 1 = no bonus). Lv 1: 60 HP/s, full in ~3 s. The multiplier acts on the final value, so it scales with level and items.
  - The bonus uses the normal out-of-combat gate: nothing heals within `regen_delay_after_damage` (3 s) of a hit, inside or outside the zone. A hit means one the Hunter takes **or lands** (his melee on a Runner or a structure, `Unit._mark_in_combat`): hitting a Wall that cannot hit back also stops his regen. HP only, no effect on cooldowns.
  - Host-authoritative in `Unit._regen` / `Unit.sanctuary_regen_factor`. Test: `tests/shop/item_shop_test` (`_test_sanctuary_regen`).
- **Starting Hunter balance (CP-22 / follow-up, superseded by WP-39 for regen):** `22.5` melee damage at `1.25` attacks/sec (`0.8s` interval), down from `25` at `1.333` attacks/sec. This reduces opening sustained damage by about `16%`. For survivability, Hunter regeneration is `3.0` HP/s after **`regen_delay_after_damage = 3.0` seconds** without taking damage (`balance/units/hunter.tres`) — same idea as wall shield recharge, in real seconds (not ticks). Movement is unchanged. The level-1 Tower deals `12` ranged damage at `1` attack/sec; its upgrades grant 10% damage/speed/range increments and smaller flat crit bonuses.
- **Hunter rewards:** each gained level queues three different stat choices. The host rolls each choice's stat, rarity, and bonus; the Hunter chooses one in the bottom-right HUD panel. Overflow levels remain queued and show one offer at a time.
- **Reward cards (WP-22):** the three choices are `StatUpgradeCard`s (`ui/hud/widgets/stat_upgrade_card.{tscn,gd}`, 200×260; the level-up popup uses the card's `compact` mode at 172×146): a large stat icon, the stat name, a big `+X` bonus, the rarity's `(min – max)` range, and an optional footer. Rarity is shown **only** by the border / background colour (Legendary also glows), never as text. The Item Shop buy cards use the same widget with a cost + `Lv N` footer. **Level-up popup placement:** `HunterUpgradePanel` is 548×200 (18 pt title, 14 pt luck hint) — the same height as the Selection Panel — and sits directly right of it in the bottom band (`hud.gd` `_layout_chrome`); the Selection Panel (portrait + level ring, stats, Seek slot) is centred on the screen. Only if the screen is too narrow for both side by side does the popup stack above the band, right-aligned. Bonus text for both comes from one helper, `StatIcons.format_bonus(stat, value, is_percent)` (`format_amount` / `format_range` for the card lines).
- **Rarity:** Basic (blue), Advanced (green), Rare (violet), and Legendary (gold) scale the base stat ranges by `1.0×`, `1.5×`, `2.25×`, and `3.5×`. Luck shifts the default rarity weights from `60/27/10/3` toward `43/27/20/10` at maximum Luck.
- **Luck:** starts at `0.10` for Hunters, is displayed in the upgrade prompt, and can itself be upgraded. It affects future offers only.
- Max-health choices raise current health by the same amount, up to the new maximum. Movement speed, melee damage, and attack speed rewards are percentage modifiers; chance and other numeric rewards are flat additions.
- **Item Shop (CP-24, scaled in WP-23):** fixed Hunter catalog entries in `ShopCatalog` spend Crystals for additional `StatModifier`s (`source = shop:<item_id>`). Each further copy of an item costs more (`economy.README.md` §4). Selling refunds the price of the last level bought and removes the matching modifier. Separate from XP level-up offers.
- **Runner:** stays at **level 1**; the selection-panel XP band is always fully violet (no XP gain).
- HUD: violet fill is counterclockwise from 12 o'clock on the dark band between the grey portrait rings (`PortraitXpRing`).

---

### 1.4. Value Semantics and Constraints

Different types of values use different numerical representations.

#### Percentage Modifiers

Percentage modifiers represent relative increases or decreases.

```text
0.20 = +20%
-0.20 = -20%
```

For example:

```text
base_value = 100
percentage_modifier = 0.20

final_value = 100 * 1.20
final_value = 120
```

#### Chances

Chance values represent probabilities between `0.0` and `1.0`.

```text
0.00 = 0%
0.10 = 10%
0.50 = 50%
1.00 = 100%
```

Chance-based stats should be clamped to this range:

```text
chance = clamp(chance, 0.0, 1.0)
```

This applies to stats such as:

- `critical_chance`
- `lifesteal_chance`

#### Multipliers

Multipliers represent a factor applied directly to another value.

```text
1.00 = 100%
1.50 = 150%
2.00 = 200%
```

For example:

```text
damage = 20
critical_damage_multiplier = 1.50

critical_damage = 20 * 1.50
critical_damage = 30
```

#### General Constraints

Unless explicitly supported by a mechanic:

```text
critical_chance >= 0.0 and <= 1.0
lifesteal_chance >= 0.0 and <= 1.0

max_health >= 0.0
health_regeneration >= 0.0
movement_speed >= 0.0

critical_damage_multiplier >= 0.0
lifesteal_amount >= 0.0
```

---

## 2. Combat Mechanics

Character stats and combat mechanics are separate concepts.

**Character stats** store and calculate numerical values.

**Combat mechanics** consume the final values of those stats to implement gameplay behavior.

Combat mechanics do not own or independently calculate character stat values. They use the final values provided by the character stat system.

Conceptually:

```text
Character Stats
│
├── melee_damage
├── ranged_damage
├── magic_damage
├── critical_chance
├── critical_damage_multiplier
├── lifesteal_chance
└── lifesteal_amount

Combat Mechanics
│
├── Critical Hit
│   ├── consumes critical_chance
│   └── consumes critical_damage_multiplier
│
└── Lifesteal
    ├── consumes lifesteal_chance
    └── consumes lifesteal_amount
```

This separation keeps stat calculation consistent while allowing combat mechanics to combine multiple stats into more complex gameplay behavior.

---

### 2.1. Critical Hits

Critical hits use two character stats:

| Stat | Description |
| --- | --- |
| `critical_chance` | Probability that an attack becomes a critical hit |
| `critical_damage_multiplier` | Damage multiplier applied when a critical hit occurs |

Example values:

```text
critical_chance = 0.20
critical_damage_multiplier = 1.50
```

This represents:

- `20%` chance to trigger a critical hit.
- `150%` damage when the critical hit occurs.

Conceptually, the mechanic works as follows:

```text
if random() < critical_chance:
    damage *= critical_damage_multiplier
```

For an attack that would normally deal `20` damage:

```text
20 * 1.50 = 30
```

The attack therefore deals `30` damage when the critical hit is triggered.

The mechanic always uses the **final calculated values** of `critical_chance` and `critical_damage_multiplier`.

For example:

```text
critical_chance.final_value
critical_damage_multiplier.final_value
```

`critical_chance` must be constrained to the range `0.0` to `1.0`.

---

### 2.2. Lifesteal

Lifesteal uses two character stats:

| Stat | Description |
| --- | --- |
| `lifesteal_chance` | Probability that lifesteal is triggered |
| `lifesteal_amount` | Amount of health restored when lifesteal is triggered |

Example values:

```text
lifesteal_chance = 0.10
lifesteal_amount = 5
```

This represents:

- `10%` chance to trigger lifesteal.
- `5` health restored when lifesteal triggers.

Conceptually, the mechanic works as follows:

```text
if random() < lifesteal_chance:
    heal(lifesteal_amount)
```

The mechanic always uses the **final calculated values** of `lifesteal_chance` and `lifesteal_amount`.

For example:

```text
lifesteal_chance.final_value
lifesteal_amount.final_value
```

`lifesteal_chance` must be constrained to the range `0.0` to `1.0`.

Lifesteal cannot restore health above the character's final `max_health` unless an explicit overhealing mechanic is implemented.

Conceptually:

```text
current_health = min(
    current_health + lifesteal_amount,
    max_health
)
```

---

### 2.3. Defense (WP-23)

Defense reduces every hit with **diminishing returns** (`CombatDamage.apply_defense`, `src/combat/damage.gd`):

```text
damage = raw * K / (K + max(defense, 0))
```

`raw` is the attacker's final damage stat after the critical-hit roll. `K` is `defense_constant` in `balance/rules/combat.tres` (`CombatConfig`); if that resource fails to load, the code falls back to `K = 100`.

| Defense | Damage taken (`K = 100`) | Reduction |
| ---: | ---: | ---: |
| 0 | 100 % | 0 % |
| 20 (`StatBlock` default; Hunter / Runner configs start at 0) | 83.3 % | 16.7 % |
| 50 | 66.7 % | 33.3 % |
| 100 | 50 % | 50 % |
| 300 | 25 % | 75 % |

Damage never reaches 0, so stacking defense (shop `+4` per buy, level-up `2–5 × rarity`) can no longer make a Hunter immune to Towers. The previous flat rule `raw - defense * 0.25` made a Hunter immune to the 12-damage Tower shot from about 48 defense on.

**Negative defense** is clamped to `0`: it never amplifies damage. The selection panel shows the effective reduction (`CombatDamage.defense_reduction`) in the Defense tooltip.

**Structures** have no `StatSheet`. Hunter melee against a structure runs through `CombatDamage.resolve_melee_vs_structure`: the crit roll applies, and defense counts as `0`, so the raw damage passes through unchanged. Lifesteal is rolled only after damage was actually applied to the structure (`CombatDamage.roll_lifesteal`).

---

## 3. Design Principles

The stat system should follow these principles.

### Single Stat Calculation

All character stats use the same calculation model:

```text
final_value = (base_value + flat_modifier) * (1 + percentage_modifier)
```

Individual gameplay systems should not implement their own alternative stat calculation logic.

### Stats Store Values

Character stats represent numerical properties of the character.

Examples:

```text
melee_damage
critical_chance
critical_damage_multiplier
lifesteal_amount
```

### Mechanics Consume Stats

Gameplay mechanics use the final calculated values of character stats.

Examples:

```text
Critical Hit
    -> critical_chance
    -> critical_damage_multiplier

Lifesteal
    -> lifesteal_chance
    -> lifesteal_amount
```

### Modifiers Change Stats, Not Mechanics

Equipment, perks, buffs, and debuffs modify character stats.

They should generally not modify the internal logic of a combat mechanic directly.

For example:

```text
Sword
    -> +5 melee_damage

Berserker Perk
    -> +20% melee_damage

Critical Ring
    -> +10% critical_chance
```

The combat mechanic then consumes the resulting final stat value.

### Final Values Are the Gameplay Interface

Gameplay systems should consume the final calculated value of a stat rather than manually accessing and combining its internal modifiers.

Conceptually:

```text
damage = melee_damage.final_value
```

rather than:

```text
damage = (
    melee_damage.base_value
    + melee_damage.flat_modifier
) * (
    1 + melee_damage.percentage_modifier
)
```

The stat system is responsible for calculating the value. Gameplay systems are responsible for using it.
