# Session handoff — CatchNRun progression rework (state 2026-12-01)

Read this first when a new Claude session (or person) continues the work. It records where the
work stands, what is running, how to resume it and what is still open. Requirements live in
`docs/progression_rework.README.md` (the Lastenheft); packages in `tasks/working_packages.README.md`.

## 1. Where we stand

Branch `feat/js/research_center` (local; nothing pushed by the assistant). Implementation plan =
Lastenheft §9.

| Step | Content | State |
| --- | --- | --- |
| 0 | Park the WP-27 draft | done (`stash@{0}`, applied in step 4, still kept) |
| 1–2 | WP-32 Hunter: XP / levels 18, skill points, skills Q/W/E/R, level-up popup, skill bar | done (in `33e9a1c`) |
| — | Extras: skill pool of 6 + loadout picker (Plunder, Phase), regen column, sandbox Test panel, farm rate `+X/s` | done (in `33e9a1c`) |
| 3 | Shop: 6 items × 3 levels, `STRUCTURE_DAMAGE` | done (in `33e9a1c`) |
| 4 | WP-33 Runner curves, plain upgrades W/T/C/H, structure bounty, item prices 100/500/2500 | done (merge `ce71782`) |
| — | WP-34 Hunter bot uses skills / points / shop | done (merge `c23929c`) |
| — | WP-35 world skill effects + status icons | done (merge `f103f51`) |
| — | Bounty raised to `round(15 + 0.3 × invested)` | done (`c4fae11`) |
| — | Research foundation for the agents (12 defs + tabs, tower spec contract) | done (`1591d39`) |
| 5–7 | WP-27 Research Center: system + UI, tower effects, base + character effects | **done** (merges `3622af1`, `b782337`, `e2c662c`; see `docs/research.README.md`) |
| 8 | Docs, checkpoints CP-45 / CP-50 / CP-51 (+ CP-52 bot, CP-53 skill effects), full run | **done 2026-12-02** (`tasks/checkpoints.README.md`); next: WP-37 playtest round |

Last full `integration_test.cmd` (import, Python, headless, smoke host + 3 bots, web export) on
`e2c662c`: **49 passed, 0 failed, 4 skipped** (interactive sandboxes). Not done anywhere: a real
playtest, browser validation (Node is missing on the dev machine).

**Update 2026-12-02:** the three Research Center agents of §2 finished and were merged; their
worktrees and branches are removed. §2 is kept as the recipe for the next parallel round.
`stash@{0}` (old WP-27/33 draft) can now be dropped. In the main tree the user has four staged
Godot re-saves (UIDs added, default values dropped) in `balance/buildings/tower.tres` and
`balance/research/{wall_shield,heal_emergency,heal_shield}.tres` — left as the user staged them.

## 2. Running work: three Research Center agents (started 2026-12-01)

Each agent works in its own git worktree, branched from `1591d39`, commits WIP after every
finished part and keeps a progress file `games/catchNrun/tasks/agent_rcN_progress.md` **inside its
worktree** (done / in progress / missing / tests / decisions). The final commit deletes it.

| Agent | Worktree (`D:\005 GitHubRepos\partybox\…`) | Branch | Scope |
| --- | --- | --- | --- |
| RC-1 system + UI | `.claude\worktrees\rc_system` | `wt/rc_system` | Research Center building (key R, one per player, 3 levels 80/400/1500), research start / countdown / cancel + 50 % refund (also on destroy), research survives the center, host validation; Research panel (tabs Tower/Base/Character, StatUpgradeCards, locked reasons, progress, cancel); Tower spec buttons [1]–[4] calling `ConstructionManager.request_specialize`; creates `docs/research.README.md`. Logic in a new `src/research/research_lab.gd`; only agent editing `building.tscn`. |
| RC-2 tower effects | `.claude\worktrees\rc_tower` | `wt/rc_tower` | Focus (damage ramp, reset on target switch), Frost (slow move + attack), Wound (cut regen + lifesteal incl. Frenzy), Warden (range); Frost / Wound as replicated timed status on the Hunter with a tint (F-7); F-9. New files `src/research/tower_specialization.gd`, `src/units/status/*`; only agent editing `unit.tscn`. |
| RC-3 base + character | `.claude\worktrees\rc_base` | `wt/rc_base` | Wall Shield, Emergency Heal, Shield Restore, Repair Efficiency, Toughness, First Aid, Light Feet (F-6 / A-5), Dodge Roll (Space, 150 px in 0.25 s, cooldown 20/16/12 s, no invulnerability). New files `src/research/base_research_effects.gd`, `runner_research_effects.gd`, `src/skills/dodge_roll.gd`. |

Shared contract (already in `1591d39`, agents must not change it): `GameManager.research_level /
research_levels / set_research_level` + signal `research_changed`; `ResearchCatalog` (12 defs,
`start_status`, `status_text`, `in_tab`, `research_for_spec`); `ResearchDef.tab`;
`Building.tower_spec` (replicated) + `Building.can_specialize`; `ConstructionManager.request_specialize`.
Balance values: `balance/research/*.tres` (agents report doubtful values instead of changing them).

Agent rules given: only their worktree; never run the smoke test (port 9082 — one runner at a
time); test with `integration_test.cmd -Godot "<godot>" -SkipSmoke -SkipWeb`; do not edit
`working_packages`, `checkpoints`, `progression_rework` (orchestrator files).

### 2.1 If a session / budget runs out — how to resume

1. `git worktree list` and `git log --oneline 1591d39..wt/rc_<name>` for each branch.
2. Read `.claude/worktrees/rc_<name>/games/catchNrun/tasks/agent_rcN_progress.md` (missing = the
   agent finished: its final commit deleted the file).
3. Unfinished: start a new agent (general-purpose) with the scope row above + the rules above,
   pointing it at the worktree path and its progress file ("continue from it, keep checkpointing").
   A still-running agent of the old session can also be resumed via SendMessage if the session
   still exists.
4. Agent-tool `isolation: "worktree"` **fails on this machine** (drive letter `d:` vs `D:` is taken
   for a redirect). Create worktrees by hand: `git worktree add -b wt/<name>
   .claude/worktrees/<name> <commit>`; `.claude/worktrees/` is listed in `.git/info/exclude`.

### 2.2 Merging when all three are done

1. Review each branch: `git diff --stat 1591d39 wt/rc_<name>`; nothing outside `games/catchNrun`.
2. `git merge --no-ff wt/rc_system`, then `wt/rc_tower`, then `wt/rc_base` (commit message +
   `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`). Expected conflict zones:
   `building.gd` (research-center hooks vs. tower targeting vs. wall shield / heal tower),
   `unit.gd` (Hunter status vs. Runner stats / dodge input, both in `_physics_process` / `_ready`),
   `docs/research.README.md` (each agent writes its own Effects section — combine them),
   `docs/controls.README.md`, `src/skills/skill_effects.gd` (RC-2 may add status icons).
3. Full run from `games/catchNrun`: `integration_test.cmd` (smoke + web included). Must be green.
4. Update `tasks/working_packages.README.md` (WP-27 status, WP-28 note), then Lastenheft §9 step 8:
   checkpoints CP-45 (WP-27), CP-50 (WP-32), CP-51 (WP-33) in `tasks/checkpoints.README.md`.
5. Cleanup: `git worktree remove .claude/worktrees/rc_<name>`, `git branch -d wt/rc_<name>`.
   `stash@{0}` (the old WP-27/33 draft) can be dropped once WP-27 is merged and green.

## 3. Open decisions (need the user)

- **XP bonus for destroying a structure?** Asked 2026-12-01, not answered. Today a structure only
  gives 0.15 XP per damage.
- **Bounty for killing a Runner** (WP-36): fixed amount, or none because the kill already
  advances the match?
- **Item prices after the bounty raise:** with 20 % the model put all 18 item levels at ~min 23;
  with 15 + 30 % it is earlier (estimated ~min 18–20, not recomputed). Calibrate after a playtest
  (WP-36 / WP-37). Model script idea: simulate Runner (curve "M", 50 % into the Mine) vs Hunter
  (60 % farming) minute by minute.
- **Farm-loop cap** (WP-28 A): mostly covered by the bounty; only 0.05 / damage on repaired
  structures can still be farmed — cap it or not?
- **Dodge Roll** values (150 px, 0.25 s, no invulnerability) are the assistant's proposal.
- Status icons above the Hunter are 18 px — readable at normal zoom? (only checked at 2.5×).

## 4. Open work after WP-27

- **WP-37 playtest round** (P0): picker, skill points / bar, Plunder / Phase, shop levels, farm
  rate, bounty pop, early Hunter vs Tower (model: fresh Hunter dies under one Lv 1 Tower after
  13 s, needs 19 s for Wall + Tower), Research effects. Plus browser validation
  (`python3 tools/validate.py` on a machine with Node).
- **WP-36** balance decisions (§3).
- **WP-26** lightweight detour pathfinding (also unblocks the bot's walk to the shop and WP-30).
- **WP-28 B** early Tower-vs-Hunter balance test — partly covered by `tests/balance/balance_curve_test`.
- **WP-29** resonance crystals + deposits, **WP-30** collector NPCs, **WP-31** several Hunters / infection.
- Runner bots do not build anything yet (they walk in circles); a simple build behaviour would
  make automated bot balance runs meaningful.

## 5. Known deviations and caveats

- Mine Lv 3 costs **65** (Lastenheft said 55) so payback rises every level (A-1).
- Walls have **no shield** until RC-3's Wall Shield research lands.
- No cast sounds for skills (SoundManager only plays global one-shots).
- Hunter bot: shopping only covered by a host-flow test; straight-line walk to the shop can stick
  on Walls (gives up after 25 s) until WP-26.
- Godot re-saves `balance/buildings/tower.tres` without `tower_damage_growth = 1.15` (equals the
  default) — keep the explicit line (`git checkout` it if it shows up as modified).

## 6. Repository / environment notes

- Godot: `C:\Users\Javi_\Desktop\Programme\GameDev\Godot_v4.7.2-stable_win64_console.exe`
  (`godot_path.local` exists only in the main checkout; pass `-Godot` in worktrees).
- `games/xp-deathmatch`: 91 modified files in the main working tree (mostly `.import`, plus
  `project.godot`, `scenes/main.tscn`) that are **not** from this work (likely a Godot re-import).
  Deliberately left uncommitted — ask the user.
- Branch `wt/econ` also exists on `origin` (as do `origin/wt/bot`, `origin/wt/fx`); the local
  `wt/econ` was kept for that reason.
- Temporary render checks use a scene under `tests/hud/_tmp_*.tscn` run windowed at
  `--resolution 1920x1080`; always delete it afterwards.

## 7. Working agreements with the user

- Replies in German. Before a larger implementation: give a short plan / update first and let
  the user decide open design questions.
- Inside `games/catchNrun/`: reading, editing and running local code needs no confirmation; ask
  when leaving that directory.
- After each step: green `integration_test.cmd`, then a short update (what changed, tests, what
  was not tested).
