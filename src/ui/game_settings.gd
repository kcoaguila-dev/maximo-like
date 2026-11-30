class_name GameSettings
extends RefCounted
## Persisted input/camera settings (user://settings.cfg). A static
## store: consumers read the statics directly, the Settings panel
## writes + saves. Any load/save failure (headless, web sandbox)
## silently leaves the defaults — settings must never break boot.

const PATH := "user://settings.cfg"

static var pad_sensitivity: float = 2.4
static var deadzone: float = 0.20
static var mouse_sensitivity: float = 1.0
static var invert_x: bool = false
static var invert_y: bool = false
static var auto_align_camera: bool = false
static var bgm_volume: float = 0.75
static var sfx_volume: float = 0.90
static var _loaded: bool = false

static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	load_settings()

static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	pad_sensitivity = clampf(float(cf.get_value("gamepad", "sensitivity", pad_sensitivity)), 0.5, 5.0)
	deadzone = clampf(float(cf.get_value("gamepad", "deadzone", deadzone)), 0.05, 0.40)
	invert_x = bool(cf.get_value("gamepad", "invert_x", invert_x))
	invert_y = bool(cf.get_value("gamepad", "invert_y", invert_y))
	mouse_sensitivity = clampf(float(cf.get_value("camera", "mouse_sensitivity", mouse_sensitivity)), 0.2, 3.0)
	auto_align_camera = bool(cf.get_value("camera", "auto_align", auto_align_camera))
	bgm_volume = clampf(float(cf.get_value("audio", "bgm_volume", bgm_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cf.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)

static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("gamepad", "sensitivity", pad_sensitivity)
	cf.set_value("gamepad", "deadzone", deadzone)
	cf.set_value("gamepad", "invert_x", invert_x)
	cf.set_value("gamepad", "invert_y", invert_y)
	cf.set_value("camera", "mouse_sensitivity", mouse_sensitivity)
	cf.set_value("camera", "auto_align", auto_align_camera)
	cf.set_value("audio", "bgm_volume", bgm_volume)
	cf.set_value("audio", "sfx_volume", sfx_volume)
	cf.save(PATH)
