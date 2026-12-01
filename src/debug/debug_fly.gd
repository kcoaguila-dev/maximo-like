class_name DebugFly
extends Node
## Debug Mode's fly / noclip controller (docs/AI_DEBUG.md), a
## child of DebugOverlay that exists only while dev mode is on.
##
## It drives the player purely through public state — no player
## script is edited: every physics frame it pre-sets the body's
## velocity (the player's own step then integrates it; gravity and
## the horizontal approach shave off a fraction, which the 3x dev
## speed absorbs), zeroes the collision layer/mask (noclip), and
## locks the input poll so the FSM never fires jumps or attacks
## mid-flight. Move input steers relative to the camera; Jump
## rises, Dodge sinks.
##
## Toggling off is symmetric: collision and input are restored,
## velocity zeroed, and a landing grace keeps resetting the
## fall-peak tracker until the knight is grounded — the lethal-
## fall rule measures the fall from where flight ended, so a dev
## who flew to the belfry roof lands normally instead of dying.

const SPEED_MULT := 3.0
const FALLBACK_SPEED := 6.4

var active := false
var _player: Node = null
var _layer := 1
var _mask := 1
var _was_locked := false
var _grace := false

func _ready() -> void:
	set_physics_process(false)

func player() -> Node:
	if _player != null and is_instance_valid(_player):
		return _player
	_player = get_tree().get_first_node_in_group("player") if get_tree() else null
	return _player

func set_fly(on: bool) -> void:
	if on == active:
		return
	var p := player()
	if on:
		if p == null:
			return
		_layer = int(p.get("collision_layer"))
		_mask = int(p.get("collision_mask"))
		_was_locked = bool(p.get("input_locked_for_test"))
		p.set("collision_layer", 0)
		p.set("collision_mask", 0)
		p.set("input_locked_for_test", true)
		p.set("move_input", Vector2.ZERO)
		active = true
		_grace = false
	else:
		active = false
		if p != null:
			p.set("collision_layer", _layer)
			p.set("collision_mask", _mask)
			p.set("input_locked_for_test", _was_locked)
			p.set("velocity", Vector3.ZERO)
			p.set("fall_peak_y", (p as Node3D).global_position.y)
			_grace = true
	set_physics_process(active or _grace)

func _physics_process(_delta: float) -> void:
	var p := player()
	if p == null:
		return
	var body := p as CharacterBody3D
	if active:
		var speed := FALLBACK_SPEED * SPEED_MULT
		var cfg: Object = p.get("cfg")
		if cfg != null and cfg.get("move_speed") != null:
			speed = float(cfg.get("move_speed")) * SPEED_MULT
		var mv := Input.get_vector("move_left", "move_right",
				"move_forward", "move_back")
		var basis := Basis.IDENTITY
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			basis = cam.global_transform.basis
		var fwd := -basis.z
		fwd.y = 0.0
		var right := basis.x
		right.y = 0.0
		var wish := Vector3.ZERO
		if fwd.length() > 0.01 and right.length() > 0.01:
			wish = right.normalized() * mv.x + fwd.normalized() * -mv.y
		var vert := 0.0
		if Input.is_action_pressed("jump"):
			vert += 1.0
		if Input.is_action_pressed("dodge"):
			vert -= 1.0
		var vel := wish * speed
		vel.y = vert * speed
		body.velocity = vel
		p.set("fall_peak_y", body.global_position.y)
	elif _grace:
		if body.is_on_floor():
			_grace = false
			set_physics_process(false)
		else:
			p.set("fall_peak_y", body.global_position.y)
