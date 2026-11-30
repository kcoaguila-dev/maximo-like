class_name TrapFloor
extends StaticBody3D
## A false slab: stand on it and it shakes for 0.3 s, then drops away.
## One-way in — the sunken room below has its own stairs back out.

var _state: int = 0  # 0 armed, 1 shaking, 2 dropping, 3 gone

func _ready() -> void:
	add_to_group("crumbling")  # never a "safe ground" anchor for gold graves
var _t: float = 0.0

func _physics_process(delta: float) -> void:
	if _state == 3:
		return
	if _state == 0:
		var ps: Array = get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			var p = ps[0]
			var d: Vector3 = p.global_position - global_position
			if absf(d.x) < 1.6 and absf(d.z) < 1.6 and p.is_on_floor() and absf(d.y) < 0.7:
				_state = 1
				_t = 0.0
	elif _state == 1:
		_t += delta
		$Slab.position.x = sin(_t * 70.0) * 0.03
		if _t >= 0.3:
			_state = 2
			$Collision.set_deferred("disabled", true)
	elif _state == 2:
		position.y -= 5.0 * delta
		_t += delta
		if _t > 1.2:
			_state = 3
			queue_free()
