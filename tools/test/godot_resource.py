"""Read a Godot .tres the way Godot loads it (offline, no Godot required).

The Godot editor drops every property whose value equals the script default when it saves
a resource (e.g. `heal_interval = 1.0` disappears from heal_tower.tres). Checking the raw
file text therefore breaks on any editor save even though nothing changed in the game.
`resource_values` merges the script's `@export var name := default` values with the
`[resource]` section of the .tres, which is what Godot actually ends up with.

    from godot_resource import resource_values
    v = resource_values("balance/rules/economy.tres")
    assert float(v["runner_starting_crystals"]) == 200.0
"""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def tres_values(rel: str) -> dict[str, str]:
    """Only what the .tres file itself stores in its [resource] section."""
    text = _read(rel)
    body = text[text.index("[resource]"):]
    return dict(re.findall(r"^(\w+) = (.+)$", body, re.M))


def script_path(rel: str) -> str:
    """res:// path of the script attached to the .tres's [resource]."""
    text = _read(rel)
    body = text[text.index("[resource]"):]
    script_id = re.search(r'^script = ExtResource\("([^"]+)"\)', body, re.M)
    assert script_id, f"{rel} has a script"
    ext = re.search(
        r'\[ext_resource type="Script"[^\]]*path="res://([^"]+)"[^\]]*id="%s"\]'
        % re.escape(script_id.group(1)),
        text,
    )
    assert ext, f"{rel}: script ext_resource {script_id.group(1)} found"
    return ext.group(1)


def script_defaults(script_rel: str) -> dict[str, str]:
    """`@export var name := value` / `@export var name: T = value` literals of a script."""
    script = _read(script_rel)
    found = dict(re.findall(r"^@export(?:_\w+\([^)]*\))? var (\w+) := ([^\s#]+)", script, re.M))
    found.update(re.findall(r"^@export(?:_\w+\([^)]*\))? var (\w+): [\w.]+ = ([^\s#:]+)", script, re.M))
    return found


def resource_values(rel: str) -> dict[str, str]:
    """Script defaults overridden by the .tres: the values Godot loads."""
    return {**script_defaults(script_path(rel)), **tres_values(rel)}
