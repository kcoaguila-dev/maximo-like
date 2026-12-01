extends Node3D
## Expanding slam ring: damages a grounded player whose distance from the
## center crosses the ring band. Jump over it to avoid (GDD boss design).

var radius: float = 0.5
var max_radius: float = 6.0
var speed: float = 5.0
var hit_done: bool = false
var source_pos: Vector3 = Vector3.ZERO

func _physics_process(delta: float) -> void:
	radius += speed * delta
	scale = Vector3(radius, 1.0, radius)
	if not hit_done:
		var ps: Array = get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			var p = ps[0]
			var d: float = Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
			if absf(d - radius) < 0.55 and p.is_on_floor():
				hit_done = true
				# "shockwave" kind: dodge-roll i-frames do not
				# protect (see PlayerDamage.take_damage) — the
				# grounded check above is the jump answer.
				p.take_damage(1, source_pos, "shockwave")
	if radius >= max_radius:
		queue_free()
