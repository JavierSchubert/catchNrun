class_name MatchTimer
extends Control
## Compact elapsed-match clock tile that sits above the minimap.


@onready var _time_label: Label = %TimeLabel


func _process(_delta: float) -> void:
	if _time_label == null:
		return
	var in_match := (
		GameManager.phase == GameManager.Phase.RUNNER_PREPARATION
		or GameManager.phase == GameManager.Phase.HUNTER_ACTIVE
		or GameManager.phase == GameManager.Phase.ENDED
	)
	visible = in_match or GameManager.sandbox_mode
	if not visible:
		return
	_time_label.text = GameManager.match_elapsed_clock()
