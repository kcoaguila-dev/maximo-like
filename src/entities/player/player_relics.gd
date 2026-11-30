class_name PlayerRelics
extends RefCounted
## Relic effect helpers (implementation behind PlayerController's
## delegators, mirroring PlayerGold). All numbers come from tuning;
## ownership lives in the pure RelicState on the player.

## Melee / heavy-chop damage multiplier: 1.5x with the Flameblade,
## 1.0 otherwise. Applied by PlayerCombat's swing and chop paths.
static func flame_mult(p) -> float:
	if p.relics != null and p.relics.has(RelicState.FLAMEBLADE):
		return p.cfg.relic_flameblade_mult
	return 1.0

static func apply_flame(p, damage: int) -> int:
	return int(round(float(damage) * flame_mult(p)))

## Quake Plunge shockwave: on a plunge landing (ground or bounce),
## a wide ground ring damages and launches every enemy in radius
## and shatters breakables — in ANY armor tier, unlike the Gold
## Sunfire ring it stacks with. The direct plunge target (skip)
## is never double-hit.
static func quake_shockwave(p, skip: Node) -> void:
	if p.relics == null or not p.relics.has(RelicState.QUAKE_PLUNGE):
		return
	var r: float = p.cfg.relic_quake_radius
	var dmg: int = p.cfg.relic_quake_damage
	var center2 := Vector2(p.global_position.x, p.global_position.z)
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if e == skip:
			continue
		if center2.distance_to(Vector2(e.global_position.x, e.global_position.z)) <= r:
			if e.take_hit(dmg, p.global_position, {"heavy": true, "plunge": false}):
				PlayerCombat.reward_kill(p, e)
	for b in p.get_tree().get_nodes_in_group("breakable"):
		if b == skip:
			continue
		if center2.distance_to(Vector2(b.global_position.x, b.global_position.z)) <= r:
			b.take_hit(dmg, p.global_position, {"heavy": true, "plunge": false})
	var ring := GoldShockwaveRing.new()
	ring.color = Color(0.90, 0.55, 0.20)
	ring.radius_max = r
	ring.duration = 0.4
	p.get_parent().add_child(ring)
	ring.global_position = p.global_position + Vector3(0, 0.25, 0)
	p.quake_performed.emit(p.global_position)

## --- Persistent relic visuals ------------------------------------
## A relic you cannot SEE is a relic that feels broken (Kazuo,
## holding the storm badge: "no visual difference tho"). Each
## relic marks the gear it empowers with a permanent emissive
## tint: flameblade fires the sword (+ rising embers), storm
## charges every shield (and the thrown disc), quake gilds the
## legs that drive the plunge. Tints duplicate the live material
## so the Fresnel rim next_pass survives.

static func _find_mesh(root: Node, mesh_name: String) -> MeshInstance3D:
	for n in root.find_children(mesh_name, "MeshInstance3D", true, false):
		return n as MeshInstance3D
	return null

static func _tint(mesh: MeshInstance3D, color: Color, energy: float) -> void:
	if mesh == null or mesh.has_meta("relic_tint"):
		return
	var m: Material = mesh.get_active_material(0)
	if m is StandardMaterial3D:
		var d: StandardMaterial3D = (m as StandardMaterial3D).duplicate() as StandardMaterial3D
		d.emission_enabled = true
		d.emission = color
		d.emission_energy_multiplier = energy
		mesh.material_override = d
		mesh.set_meta("relic_tint", true)

static func apply_visuals(p: Node) -> void:
	if p.relics == null:
		return
	var visual: Node = p.body_pivot.get_node_or_null("Visual")
	if visual == null:
		return
	if p.relics.has("flameblade"):
		_tint(_find_mesh(visual, "1H_Sword"), Color(1.0, 0.42, 0.08), 1.1)
		_tint(_find_mesh(visual, "2H_Sword"), Color(1.0, 0.42, 0.08), 1.1)
		_add_embers(visual)
	if p.relics.has("storm_boomerang"):
		for shield_name in ["Badge_Shield", "Rectangle_Shield", "Round_Shield", "Spike_Shield"]:
			_tint(_find_mesh(visual, shield_name), Color(0.45, 0.8, 1.0), 0.85)
	if p.relics.has("quake_plunge"):
		_tint(_find_mesh(visual, "Knight_LegLeft"), Color(0.9, 0.58, 0.14), 0.5)
		_tint(_find_mesh(visual, "Knight_LegRight"), Color(0.9, 0.58, 0.14), 0.5)

static func _add_embers(visual: Node) -> void:
	var sword: MeshInstance3D = _find_mesh(visual, "1H_Sword")
	if sword == null or sword.get_parent() == null:
		return
	var host: Node = sword.get_parent()
	if host.get_node_or_null("FlameEmbers") != null:
		return
	var em := CPUParticles3D.new()
	em.name = "FlameEmbers"
	em.amount = 10
	em.lifetime = 0.55
	em.local_coords = false
	em.direction = Vector3(0, 1, 0)
	em.spread = 28.0
	em.gravity = Vector3(0, 1.4, 0)
	em.initial_velocity_min = 0.25
	em.initial_velocity_max = 0.5
	em.scale_amount_min = 0.012
	em.scale_amount_max = 0.03
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(1.0, 0.55, 0.15)
	quad.material = qm
	em.mesh = quad
	host.add_child(em)
