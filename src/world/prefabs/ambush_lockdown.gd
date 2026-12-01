class_name AmbushLockdown
extends Node3D
## Catacomb lockdown: stepping into the hall's heart drops iron bars on
## both doors and two waves pour in. Clear them and the bars rise with
## a chime. Wave kills feed the stage counter via the spawned signal.

signal spawned(enemy)

const SkeletonScene := preload("res://src/entities/enemies/crypt_skeleton.tscn")
const BoneguardScene := preload("res://src/entities/enemies/shielded_boneguard.tscn")
const SpitterScene := preload("res://src/entities/enemies/grave_spitter.tscn")

var wave_total: int = 4
var triggered: bool = false
var cleared: bool = false
var bars_down: bool = false
var wave_enemies: Array = []
var _wave: int = 0
var _bars: Array = []

func _ready() -> void:
	add_to_group("ambush_lockdown")
	# Bars and spawns are relative to this node's origin (the hall
	# centre): the v2 catacombs place it at (30, 6, -58), doors 6.5 m
	# to either side along the corridor axis.
	_make_bar(global_position + Vector3(0, 0.05, 6.5))
	_make_bar(global_position + Vector3(0, 0.05, -6.5))
	call_deferred("_wire_player")

## Death must never seal the player out (Kazuo, 2026-12-01:
## dying mid-lockdown left the bars down with the wave alive
## inside, and re-entry meant circling the whole building —
## "bad design"). On death the lockdown stands down
## completely: bars rise, the wave dissolves, and the hall
## re-arms for the next attempt.
func _wire_player() -> void:
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0 and ps[0].has_signal("death_begun"):
		ps[0].death_begun.connect(_on_player_death)

func _on_player_death(_dropped: int) -> void:
	if not triggered or cleared:
		return
	triggered = false
	bars_down = false
	_wave = 0
	for e in wave_enemies:
		if is_instance_valid(e):
			e.queue_free()
	wave_enemies.clear()
	for b in _bars:
		_set_bar(b, false)

func _make_bar(at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.2, 4.3, 0.35)
	shape.shape = box
	shape.position = Vector3(0, 2.15, 0)
	shape.disabled = true
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.2, 4.3, 0.35)
	mesh.mesh = bm
	mesh.position = Vector3(0, 2.15, 0)
	mesh.visible = false
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.16, 0.2)
	mat.metallic = 0.6
	mesh.material_override = mat
	body.add_child(shape)
	body.add_child(mesh)
	add_child(body)
	body.global_position = at + Vector3(0, 5.0, 0)  # parked overhead
	_bars.append({"body": body, "shape": shape, "mesh": mesh, "at": at})

func _physics_process(_delta: float) -> void:
	if triggered:
		return
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() == 0:
		return
	# Dead-player guard (P1, 2026-12-02): _on_player_death
	# re-arms the hall (triggered = false) at death_begun, but
	# the corpse lies inside the trigger box for the whole
	# DeadState beat — without this guard the very next physics
	# frame re-triggered, dropping the bars and respawning
	# wave 1 over the corpse. The hall only re-arms for a
	# LIVING player walking back in after respawn.
	if ps[0].death_seq >= 0.0 or (ps[0].armor != null and ps[0].armor.is_dead()):
		return
	var pp: Vector3 = ps[0].global_position
	var c: Vector3 = global_position
	if absf(pp.x - c.x) < 3.5 and absf(pp.z - c.z) < 4.0 and absf(pp.y - c.y) < 1.5:
		_trigger()

func _set_bar(b: Dictionary, down: bool) -> void:
	b.body.global_position = b.at if down else b.at + Vector3(0, 5.0, 0)
	b.shape.set_deferred("disabled", not down)
	b.mesh.visible = down

func _trigger() -> void:
	triggered = true
	bars_down = true
	for b in _bars:
		_set_bar(b, true)
	get_tree().call_group("audio_manager", "play", "bell_chime")
	_spawn_wave(1)

func _spawn_wave(n: int) -> void:
	_wave = n
	wave_enemies.clear()
	var specs: Array = []
	if n == 1:
		specs = [[SkeletonScene, Vector3(-4, 0.05, -4)], [SkeletonScene, Vector3(4, 0.05, -4)]]
	else:
		specs = [[BoneguardScene, Vector3(0, 0.05, -5)], [SpitterScene, Vector3(4.5, 0.05, 3.5)]]
	for s in specs:
		var e = s[0].instantiate()
		get_parent().add_child(e)
		e.global_position = global_position + s[1]
		e.died.connect(_on_wave_enemy_died)
		wave_enemies.append(e)
		spawned.emit(e)

func _on_wave_enemy_died(e) -> void:
	wave_enemies.erase(e)
	if wave_enemies.size() > 0 or cleared:
		return
	if _wave == 1:
		_spawn_wave(2)
	else:
		cleared = true
		bars_down = false
		for b in _bars:
			_set_bar(b, false)
		get_tree().call_group("audio_manager", "play", "bell_chime")
