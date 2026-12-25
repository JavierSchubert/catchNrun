class_name RmbIntent
extends RefCounted
## What a right-click at a point would do (docs/controls.README.md §6 Cursor Feedback).
##
## One decision, two readers: the right-click handlers (Unit._unhandled_input,
## BuildingPanel heal / attack focus) act on it, and CursorManager shows it as the mouse cursor. So the
## cursor can never promise an action the click does not do.
##
## An intent is a Dictionary {kind, enabled, target}: `enabled` false means "this action, but
## not here" (a full structure for the wrench, a shop out of reach, a heal focus out of range);
## the cursor shows it greyed and the click falls back to a plain move.

enum Kind {
	MOVE, ## Default: walk there (or nothing to do). Normal cursor.
	ATTACK, ## Hunter: an enemy he can attack; Tower(s) selected: a Hunter to focus. Sword.
	ATTACK_MOVE, ## Attack-move armed with A: the next left click attack-moves. Sword + crosshair.
	REPAIR, ## Runner: an own structure RepairSkill accepts. Wrench.
	HEAL, ## Heal Tower(s) selected: an own structure that becomes their heal focus. Green cross.
	SHOP, ## The Item Shop, opened when the unit is in reach. Coin pouch.
	RESEARCH, ## Runner: an own built Research Center; opens its research. Test tube.
	MINE, ## Runner: a mineral deposit; greyed until Mineral Mining is researched. Pickaxe.
}


static func make(kind: Kind, target: Node = null, enabled := true) -> Dictionary:
	return {"kind": kind, "target": target, "enabled": enabled}


static func move() -> Dictionary:
	return make(Kind.MOVE)


## True when the click should perform `kind` (not the greyed "not here" variant).
static func performs(intent: Dictionary, kind: Kind) -> bool:
	return int(intent.get("kind", Kind.MOVE)) == kind and bool(intent.get("enabled", false))


## The intent under the mouse, which points at `on_ground`. `decide` (position -> intent) is asked
## for what the cursor touches; in 3D that is the model first (WorldView.touched) and, if nothing
## can be done with it, the ground behind it.
static func under_mouse(viewport: Viewport, on_ground: Vector2, decide: Callable) -> Dictionary:
	var place := WorldView.touched(viewport, on_ground)
	var intent: Dictionary = decide.call(place)
	if place == on_ground or (int(intent["kind"]) != Kind.MOVE and bool(intent["enabled"])):
		return intent
	var behind: Dictionary = decide.call(on_ground)
	return behind if int(behind["kind"]) != Kind.MOVE else intent


## Heal focus intent for own Heal Tower(s) `towers` with `target` under the cursor
## (BuildingPanel.heal_focus_structure_at) and `foreign` = another player's structure there.
##   own structure some tower can focus -> HEAL       (the click sets the focus)
##   own structure no tower can focus   -> HEAL, off  (out of range / the tower itself)
##   another player's structure         -> HEAL, off  (the click resets, like the ground)
##   ground                             -> MOVE       (the click resets to nearest-damaged)
static func heal_focus(towers: Array[Building], target: Building, foreign: Building = null) -> Dictionary:
	if towers.is_empty():
		return move()
	if target != null:
		for tower in towers:
			if tower.can_heal_focus(target):
				return make(Kind.HEAL, target)
		return make(Kind.HEAL, target, false)
	if foreign != null:
		return make(Kind.HEAL, foreign, false)
	return move()


## Attack focus intent for own Tower(s) `towers` with an enemy Hunter `hunter` under the cursor.
##   Hunter some tower can shoot -> ATTACK       (the click focuses him)
##   Hunter out of every range   -> ATTACK, off  (the click resets, like the ground)
##   ground                      -> MOVE         (the click resets to the nearest Hunter)
static func tower_attack(towers: Array[Building], hunter: Unit) -> Dictionary:
	if towers.is_empty() or hunter == null:
		return move()
	for tower in towers:
		if tower.can_attack_focus(hunter):
			return make(Kind.ATTACK, hunter)
	return make(Kind.ATTACK, hunter, false)
