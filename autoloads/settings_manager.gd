extends Node
## Persists audio / display preferences and applies them at boot.

signal graphics_changed

const SAVE_PATH := "user://settings.cfg"

var fullscreen: bool = false
## ViewQuality.Setting: how finely the 3D view is drawn.
var graphics: int = ViewQuality.Setting.AUTO
## The next step under the match title (ObjectivePanel); off for players who know the game.
var hints: bool = true
## Chosen look per RoleConfig.Role (SkinScreen, SkinProgress).
var skins := PackedInt32Array([0, 0])
## The skins earned on this computer.
var progress := SkinProgress.new()


func _ready() -> void:
	progress = SkinProgress.new((load("res://balance/rules/match.tres") as MatchConfig).wins_per_skin)
	load_settings()
	apply_display()
	# SoundManager may not be ready yet; defer bus sync one frame.
	call_deferred("_sync_audio_from_disk")


func apply_display() -> void:
	if OS.has_feature("web"):
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func set_graphics(setting: int) -> void:
	graphics = clampi(setting, 0, ViewQuality.SETTING_NAMES.size() - 1)
	graphics_changed.emit()
	save_settings()


func set_hints(enabled: bool) -> void:
	hints = enabled
	_save_player()


func skin_for(role: int) -> int:
	return skins[clampi(role, 0, skins.size() - 1)]


func set_skin(role: int, index: int) -> void:
	if role < 0 or role >= skins.size():
		return
	skins[role] = index
	_save_player()


## A match won in `role` wearing `look`. Returns the look it unlocked, or SkinProgress.NONE.
func add_win(role: int, look: int) -> int:
	var unlocked := progress.add_win(role, look)
	_save_player()
	return unlocked


## Tests and bots must not change the choice and the wins of whoever runs them.
func _save_player() -> void:
	if DisplayServer.get_name() != "headless":
		save_settings()


func persist_audio() -> void:
	if SoundManager == null:
		return
	save_settings()


func save_settings() -> void:
	var config := ConfigFile.new()
	if SoundManager != null:
		config.set_value("audio", "music_volume", SoundManager.music_volume)
		config.set_value("audio", "sfx_volume", SoundManager.sfx_volume)
		config.set_value("audio", "music_muted", SoundManager.music_muted)
		config.set_value("audio", "sfx_muted", SoundManager.sfx_muted)
	config.set_value("video", "fullscreen", fullscreen)
	config.set_value("video", "graphics", graphics)
	config.set_value("player", "hints", hints)
	config.set_value("player", "skins", skins)
	config.set_value("player", "skin_wins", progress.to_data())
	config.save(SAVE_PATH)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	fullscreen = bool(config.get_value("video", "fullscreen", fullscreen))
	graphics = clampi(int(config.get_value("video", "graphics", graphics)), 0, ViewQuality.SETTING_NAMES.size() - 1)
	if DisplayServer.get_name() != "headless":
		hints = bool(config.get_value("player", "hints", hints))
		progress.from_data(config.get_value("player", "skin_wins", {}))
		skins = GameManager._normalize_skins(config.get_value("player", "skins", skins))
		for role in skins.size():
			if not progress.is_unlocked(role, skins[role]):
				skins[role] = 0


func _sync_audio_from_disk() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		SoundManager.apply_bus_settings()
		SoundManager.ensure_music()
		return
	var music_vol := float(config.get_value("audio", "music_volume", SoundManager.music_volume))
	var sfx_vol := float(config.get_value("audio", "sfx_volume", SoundManager.sfx_volume))
	# Guard against a broken first save that wrote 0 and silenced everything.
	SoundManager.music_volume = music_vol if music_vol > 0.001 else SoundManager.music_volume
	SoundManager.sfx_volume = sfx_vol if sfx_vol > 0.001 else SoundManager.sfx_volume
	SoundManager.music_muted = bool(config.get_value("audio", "music_muted", SoundManager.music_muted))
	SoundManager.sfx_muted = bool(config.get_value("audio", "sfx_muted", SoundManager.sfx_muted))
	SoundManager.apply_bus_settings()
	SoundManager.ensure_music()
