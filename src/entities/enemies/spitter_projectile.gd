extends Area3D
## Lobbed skull projectile: ballistic, damages the player on contact.

var velocity: Vector3 = Vector3.ZERO
var life: float = 2.5
var source_pos: Vector3 = Vector3.ZERO
var reflected: bool = false
var _speed0: float = 0.0

func launch(from: Vector3, target: Vector3, flight_time: float, gravity: float) -> void:
	global_position = from
	source_pos = from
	var disp: Vector3 = target - from
	velocity = Vector3(disp.x / flight_time, (disp.y - 0.5 * -gravity * flight_time * flight_time) / flight_time, disp.z / flight_time)
	_speed0 = velocity.length()

func _ready() -> void:
	add_to_group("projectiles")
	body_entered.connect(_on_body)

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if not reflected:
		velocity.y -= 22.0 * delta
	global_position += velocity * delta

func _on_body(body: Node) -> void:
	if body.is_in_group("player"):
		if reflected:
			return  # your own returned orb cannot hurt you
		# A guard raised inside the parry window sends it back: the whole
		# parry reward (charge, chime, burst) fires inside take_damage.
		if body.take_damage(1, source_pos) == "parried":
			_reflect(body)
			return
		queue_free()
	elif reflected and body.is_in_group("enemies") and not body.has_signal("boss_died"):
		if body.take_hit(30, global_position, {"heavy": true}):
			var ps: Array = get_tree().get_nodes_in_group("player")
			if ps.size() > 0:
				PlayerCombat.reward_kill(ps[0], body)
		queue_free()
	elif reflected and body.is_in_group("breakable"):
		body.take_hit(20, global_position, {"heavy": true})
		queue_free()
	elif body is StaticBody3D or body is AnimatableBody3D:
		# World geometry - walls, floors, pillars, the catacombs
		# roof: the orb splats here instead of passing through
		# (it previously ignored every body it had no rule for).
		queue_free()

func _reflect(p) -> void:
	reflected = true
	life = 2.5
	var back: Vector3 = source_pos + Vector3(0, -0.5, 0) - global_position
	if back.length() < 0.1:
		back = -velocity
	velocity = back.normalized() * _speed0 * 2.0
	var mi: MeshInstance3D = get_node_or_null("Mesh")
	if mi and mi.material_override:
		var m: StandardMaterial3D = mi.material_override.duplicate()
		m.albedo_color = Color(1.0, 0.85, 0.3)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.75, 0.2)
		m.emission_energy_multiplier = 1.6
		mi.material_override = m
