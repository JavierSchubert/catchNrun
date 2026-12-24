# catchNrun agent workflow

Applies to work inside `games/catchNrun/`, on top of the repository `AGENTS.md`.

## Test only what the change touches

- While developing: `.\integration_test.cmd -Quick` (uncommitted changes) or
  `.\integration_test.cmd -Quick -Base main` (whole branch). It runs the import, the Python checks
  and only the test scenes `tools/test/select_tests.py` picks; the smoke test only for network
  code; no web export. Use `-Filter <name>` to rerun one scene while fixing it.
- When the feature is done: one `-Quick` run, then `python tools/build.py --game catchNrun`
  (repository root) for the web export the user playtests. Report both.
- The full run (`.\integration_test.cmd` without `-Quick`, or `python3 tools/validate.py` at the
  repository root) is for merges and when the user asks for it, not after every change.
- If `-Quick` reports "no test refers to FILE", add a test only when the file holds logic
  (rules, economy, math, state); pure layout / visuals do not need one.

## Writing tests

- New tests go into an existing scene of the matching area (`tests/<area>/*_test.gd`) as a new
  `_test_*` function. Create a new scene only for a new area: every scene costs a Godot start.
- Test mechanics, not tuning: read prices, rates and HP from the balance data
  (`ShopCatalog.cost_for`, `GameManager.economy_config.*`, `def.hp_for_level`, `max_health * 0.5`).
  Never pin a number the sandbox can change.
- Scenes run with `--fixed-fps 60`: frames and `create_timer` advance game time without waiting
  for the clock. Avoid OS clocks (`Time.get_ticks_msec`, `OS.delay_msec`) in tests, and keep
  `_until(...)` timeouts close to what is needed.
- Interactive scenes are `*_playground.tscn`; only `*_test.tscn` scenes that end with
  `get_tree().quit(<code>)` are automated tests.
- Balance design goals belong in `tests/balance/balance_curve_report.tscn` (a report, exit 0).
