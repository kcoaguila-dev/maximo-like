class_name EnemySteering
extends RefCounted
## Enemy locomotion steering (Phase E split of enemy_base.gd):
## the attack-director holding pattern, boids-lite pack
## separation, and facing. Static helpers taking the enemy;
## EnemyBase keeps delegating wrappers with the original
## names, so subclasses (crow, spitter) are untouched.

## Attack-director holding pattern: circle the player at the
## flank ring, drifting tangentially (deterministic side per
## instance) with a soft radial spring onto the ring itself.
static func circle_player(e, to_p: Vector3, dist: float) -> void:
	var hold: float = e.attack_range + EnemyBase.tuning_cfg().director_flank_distance
	var inward: Vector3 = to_p.normalized()
	var side: float = 1.0 if e.get_instance_id() % 2 == 0 else -1.0
	var tangent := Vector3(-inward.z, 0, inward.x) * side
	var radial: Vector3 = inward * clampf((dist - hold) * 1.5, -1.0, 1.0)
	var dir: Vector3 = (tangent * 0.8 + radial).normalized()
	var push: Vector3 = separation_push(e)
	if push.length() > 0.01:
		dir = (dir + push * 1.4).normalized()
	e.velocity.x = dir.x * e.move_speed * 0.7
	e.velocity.z = dir.z * e.move_speed * 0.7
	face(e, inward)

## Boids-lite separation: packmates inside ~1.15 m push apart,
## so a hunting pack rings the player instead of stacking into
## one camera-blocking column of bones on the same spot.
static func separation_push(e) -> Vector3:
	var push := Vector3.ZERO
	for o in e.get_tree().get_nodes_in_group("enemies"):
		if o == e or not is_instance_valid(o):
			continue
		var away: Vector3 = e.global_position - (o as Node3D).global_position
		away.y = 0.0
		var d: float = away.length()
		if d > 0.01 and d < 1.15:
			push += away / d * (1.15 - d)
	return push

static func face(e, dir: Vector3) -> void:
	if dir.length() > 0.01:
		e.rotation.y = atan2(-dir.x, -dir.z)

## Turn-capped facing (chase only): rotate toward dir along the
## shortest arc, at most max_step radians this frame — a chasing
## enemy swings its body around instead of snapping. The
## windup-start snap deliberately stays instant (face() above):
## that snap is the player's commitment read.
static func face_capped(e, dir: Vector3, max_step: float) -> void:
	if dir.length() <= 0.01:
		return
	var target: float = atan2(-dir.x, -dir.z)
	var diff: float = wrapf(target - e.rotation.y, -PI, PI)
	e.rotation.y += clampf(diff, -max_step, max_step)
