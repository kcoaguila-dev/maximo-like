class_name ArsenalState
extends RefCounted
## Pure cross-stage arsenal for the back-carried Soul Weapon
## (Part 1). Zero Node dependencies: the player owns one
## instance; pedestals/vaults unlock through it (Part 2), and
## combat/HUD read stats or listen for the signal. Unlocks
## persist across stages via a ConfigFile — but ALL disk I/O is
## skipped in headless runs so the suites stay deterministic;
## tests exercise the in-memory serialize/deserialize path.

signal arsenal_changed(equipped_id: String)

const IRON_BASTARD := "iron_bastard"
const SOUL_GREATSWORD := "soul_greatsword"
const SAVE_PATH := "user://grimwarden_arsenal.cfg"
const DISPLAY_NAMES: Dictionary = {
	IRON_BASTARD: "IRON BASTARD",
	SOUL_GREATSWORD: "SOUL GREATSWORD",
}

var _unlocked: Dictionary = {IRON_BASTARD: true}
var equipped: String = IRON_BASTARD

static func display_name(weapon_id: String) -> String:
	return str(DISPLAY_NAMES.get(weapon_id, weapon_id.to_upper()))

## Unlocks a weapon. Returns true only the first time — a
## re-opened vault never re-fires the change signal.
func unlock(weapon_id: String) -> bool:
	if weapon_id == "" or _unlocked.has(weapon_id):
		return false
	_unlocked[weapon_id] = true
	arsenal_changed.emit(equipped)
	return true

func is_unlocked(weapon_id: String) -> bool:
	return _unlocked.has(weapon_id)

func unlocked_ids() -> Array:
	return _unlocked.keys()

## Equips an unlocked weapon; locked or unknown ids fail closed.
func equip(weapon_id: String) -> bool:
	if not is_unlocked(weapon_id) or equipped == weapon_id:
		return false
	equipped = weapon_id
	arsenal_changed.emit(equipped)
	return true

## Combat stats for one weapon, all numbers from TuningConfig.
## min_dot is the frontal-arc facing threshold (lower = wider
## cleave); shatter = the hit breaks a Boneguard shield outright.
func weapon_stats(weapon_id: String, cfg: TuningConfig) -> Dictionary:
	match weapon_id:
		SOUL_GREATSWORD:
			return {"damage_mult": cfg.soul_greatsword_damage_mult,
				"range_bonus": cfg.soul_greatsword_range_bonus,
				"min_dot": 0.0, "shatter": true}
		_:
			return {"damage_mult": cfg.iron_bastard_damage_mult,
				"range_bonus": cfg.iron_bastard_range_bonus,
				"min_dot": 0.2, "shatter": false}

# --- Persistence -------------------------------------------------

## In-memory snapshot (the exact shape the ConfigFile stores).
func serialize() -> Dictionary:
	return {"unlocked": unlocked_ids(), "equipped": equipped}

## Restores a snapshot; unknown/locked equipped ids fall back
## to the Iron Bastard (fail-closed, never equips air).
func deserialize(data: Dictionary) -> void:
	_unlocked = {IRON_BASTARD: true}
	for id in (data.get("unlocked", []) as Array):
		_unlocked[str(id)] = true
	var want: String = str(data.get("equipped", IRON_BASTARD))
	equipped = want if is_unlocked(want) else IRON_BASTARD
	arsenal_changed.emit(equipped)

static func _disk_allowed() -> bool:
	return DisplayServer.get_name() != "headless"

## Writes unlocks to user:// (no-op headless / in tests).
func save_game() -> void:
	if not _disk_allowed():
		return
	var cf := ConfigFile.new()
	cf.set_value("arsenal", "unlocked", unlocked_ids())
	cf.set_value("arsenal", "equipped", equipped)
	cf.save(SAVE_PATH)

## Reads unlocks back (no-op headless / missing file: defaults).
func load_game() -> void:
	if not _disk_allowed():
		return
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	deserialize({"unlocked": cf.get_value("arsenal", "unlocked", []),
		"equipped": cf.get_value("arsenal", "equipped", IRON_BASTARD)})
