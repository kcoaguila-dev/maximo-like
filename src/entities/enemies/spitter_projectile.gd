extends Area3D
## Lobbed skull projectile: ballistic, damages the player on contact.

var velocity: Vector3 = Vector3.ZERO
var life: float = 2.5
var source_pos: Vector3 = Vector3.ZERO

func launch(from: Vector3, target: Vector3, flight_time: float, gravity: float) -> void:
	global_position = from
	source_pos = from
	var disp: Vector3 = target - from
	velocity = Vector3(disp.x / flight_time, (disp.y - 0.5 * -gravity * flight_time * flight_time) / flight_time, disp.z / flight_time)

func _ready() -> void:
	add_to_group("projectiles")
	body_entered.connect(_on_body)

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	velocity.y -= 22.0 * delta
	global_position += velocity * delta

func _on_body(body: Node) -> void:
	if body.is_in_group("player"):
		body.take_damage(1, source_pos)
	queue_free()
