extends OptionButton
## Quality of the 3D view (ViewQuality.Setting) in the settings overlay.


func _ready() -> void:
	for text: String in ViewQuality.SETTING_NAMES:
		add_item(text)
	selected = SettingsManager.graphics
	item_selected.connect(SettingsManager.set_graphics)
