extends CheckButton
## Shows or hides the next step in a match (ObjectivePanel) in the settings overlay.


func _ready() -> void:
	button_pressed = SettingsManager.hints
	toggled.connect(SettingsManager.set_hints)
