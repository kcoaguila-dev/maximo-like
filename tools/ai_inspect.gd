extends SceneTree
## AI inspector: boots a scene headless, optionally drives the
## knight into a real fight through the public input hooks, and
## writes a structured JSON state report an AI agent (or a human)
## can diff and reason over — no pixels, no guessing.
##   godot --headless --path . --script res://tools/ai_inspect.gd -- --scene stage --fight
## Args: --scene stage|gym (default stage), --frames N settle
## frames (default 90), --fight (walk at the nearest enemy and
## trade blows for up to 900 frames, tracing its attack cycle).
## Report: ai_reports/inspect_<scene>.json (also echoed compactly).
## Everything optional is read via get()/get_node_or_null so the
## tool survives refactors of the classes it inspects.

const CombatDirectorScript := preload("res://src/core/combat_director.gd")

var _trace: Array = []

func _initialize() -> void:
	_run.call_deferred()

func _arg(name: String, fallback: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == name and i + 1 < args.size():
			return args[i + 1]
		if args[i].begins_with(name + "="):
			return args[i].trim_prefix(name + "=")
	return fallback

func _has_flag(name: String) -> bool:
	return OS.get_cmdline_user_args().has(name)

func _v3(v: Vector3) -> Array:
	return [ snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01) ]

func _enemy_row(e: Node, player: Node) -> Dictionary:
	var row: Dictionary = {"name": e.name, "scene": e.scene_file_path.get_file()}
	if e is Node3D and player is Node3D:
		row["pos"] = _v3(e.global_position)
		row["dist_to_player"] = snappedf(e.global_position.distance_to(player.global_position), 0.01)
	for key in ["hp", "hp_max", "windup", "cur_telegraph", "cooldown", "stagger", "attack_range", "attack_variant", "dead"]:
		var val = e.get(key)
		if val != null:
			row[key] = snappedf(val, 0.001) if val is float else val
	if e.get("windup") != null and float(e.get("windup")) >= 0.0 and float(e.get("cur_telegraph")) > 0.0:
		row["windup_progress"] = snappedf(float(e.get("windup")) / float(e.get("cur_telegraph")), 0.01)
	row["holds_attack_token"] = CombatDirectorScript.shared().holds(e)
	var ap = e.get_node_or_null("Visual/AnimationPlayer")
	if ap != null:
		row["anim_clip"] = ap.current_animation
		row["anim_playing"] = ap.is_playing()
	return row

func _run() -> void:
	var scene_key: String = _arg("--scene", "stage")
	var settle: int = int(_arg("--frames", "90"))
	var path: String = "res://src/world/stages/stage_01_graveyard.tscn" if scene_key != "gym" \
		else "res://src/world/stages/greybox_gym.tscn"
	var world = load(path).instantiate()
	root.add_child(world)
	for i in settle:
		await physics_frame
	var players: Array = get_nodes_in_group("player")
	var player: Node = players[0] if players.size() > 0 else null
	var am: Node = world.get_node_or_null("AudioManager")
	if _has_flag("--fight") and player != null:
		await _fight(player, am)
	var report: Dictionary = {"scene": scene_key, "frames_settled": settle}
	if player != null:
		var prow: Dictionary = {"pos": _v3(player.global_position), "vel": _v3(player.velocity)}
		for key in ["lives", "gold", "spirits", "invuln_left", "hurt_left", "shield_durability"]:
			var val = player.get(key)
			if val != null:
				prow[key] = snappedf(val, 0.001) if val is float else val
		var armor = player.get("armor")
		if armor != null and armor.get("tier") != null:
			prow["armor_tier"] = armor.get("tier")
		var fsm = player.get("fsm")
		if fsm != null and fsm.get("current_name") != null:
			prow["fsm_state"] = fsm.get("current_name")
		report["player"] = prow
	var foes: Array = []
	for e in get_nodes_in_group("enemies"):
		foes.append(_enemy_row(e, player))
	report["enemies"] = foes
	report["enemies_alive"] = foes.filter(func(r): return not bool(r.get("dead", false))).size()
	if am != null and am.get("cue_log") != null:
		var log: Array = am.get("cue_log")
		report["audio_cues_tail"] = log.slice(maxi(0, log.size() - 25))
	if not _trace.is_empty():
		report["fight_trace"] = _trace
	var dir: String = ProjectSettings.globalize_path("res://ai_reports")
	DirAccess.make_dir_recursive_absolute(dir)
	var out_path: String = dir + "/inspect_" + scene_key + ".json"
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("AI_INSPECT scene=", scene_key, " enemies=", report["enemies_alive"], "/", foes.size(),
		" report=", out_path)
	for r in foes:
		print("AI_INSPECT foe ", r["name"], " dist=", r.get("dist_to_player", -1),
			" hp=", r.get("hp", "?"), " windup=", r.get("windup", -1),
			" token=", r.get("holds_attack_token", false), " anim=", r.get("anim_clip", ""))
	for t in _trace:
		print("AI_INSPECT trace ", t)
	quit()

## Drive the knight at the nearest living enemy with the real
## input hooks and trace the enemy's attack cycle: windup start
## (clip + cues), the strike frame, and whether damage landed.
func _fight(player: Node, am: Node) -> void:
	# Drive through the public hooks: the input poll overwrites
	# set_move() every physics frame unless the test lock is set
	# (run_combat does the same). Without this the knight stands
	# still and the trace reads dist forever — the tool's original
	# bug, found 2026-12-01 when the fight trace was first verified
	# end to end.
	player.set("input_locked_for_test", true)
	var foe: Node = null
	var best: float = 1e9
	# Prefer the nearest crypt skeleton (a reachable ground melee
	# foe in both scenes); fall back to the nearest living enemy.
	for want_skeleton in [true, false]:
		if foe != null:
			break
		for e in get_nodes_in_group("enemies"):
			if e is Node3D and not bool(e.get("dead")):
				if want_skeleton and not str(e.scene_file_path).contains("skeleton"):
					continue
				var d: float = player.global_position.distance_to(e.global_position)
				if d < best:
					best = d
					foe = e
	if foe == null:
		_trace.append("no living enemy found")
		return
	var started: Dictionary = {}
	foe.attack_started.connect(func(v: int) -> void:
		var ap = foe.get_node_or_null("Visual/AnimationPlayer")
		_trace.append("windup_start variant=%d clip=%s cues_tail=%s" % [
			v, ap.current_animation if ap != null else "?",
			(am.get("cue_log") as Array).slice(maxi(0, (am.get("cue_log") as Array).size() - 3)) if am != null else []]))
	foe.struck.connect(func(radius: float, spin: bool) -> void:
		_trace.append("struck radius=%.2f spin=%s player_invuln=%.2f" % [
			radius, str(spin), float(player.get("invuln_left"))]))
	var tier0: int = int(player.get("armor").get("tier")) if player.get("armor") != null \
		and player.get("armor").get("tier") != null else -1
	started["tier"] = tier0
	for i in 900:
		await physics_frame
		if foe == null or not is_instance_valid(foe) or bool(foe.get("dead")):
			_trace.append("foe died or freed at frame %d" % i)
			break
		var to: Vector3 = foe.global_position - player.global_position
		to.y = 0.0
		var dist: float = to.length()
		if dist > 1.6:
			# Camera-relative wish dir: the rig yaw is fixed in the
			# gym/stage boot state, so world dir maps straight in.
			player.set_move(Vector2(to.normalized().x, to.normalized().z))
		else:
			player.set_move(Vector2.ZERO)
			if i % 45 == 0:
				player.do_attack_press()
		if i % 120 == 0:
			_trace.append("frame %d dist=%.2f foe_windup=%.2f foe_hp=%s" % [
				i, dist, float(foe.get("windup")), str(foe.get("hp"))])
	player.set_move(Vector2.ZERO)
	var armor = player.get("armor")
	_trace.append("end player_tier=%s (was %s) foe_hp=%s" % [
		str(armor.get("tier")) if armor != null else "?", str(tier0), str(foe.get("hp"))])
