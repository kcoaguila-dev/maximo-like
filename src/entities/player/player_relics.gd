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

## Glass Ember curse (Phase C): melee hits deal +40% while the
## cursed relic is owned. Spirit/gold gains double at the
## controller's add_* choke points instead.
static func curse_mult(p) -> float:
	if p.relics != null and p.relics.has(RelicState.GLASS_EMBER):
		return p.cfg.glass_ember_damage_mult
	return 1.0

## The full melee multiplier chain (Flameblade x Glass Ember),
## applied by PlayerCombat's swing / chop / spin / air / plunge
## paths — one rounding at the end.
static func apply_melee(p, damage: int) -> int:
	return int(round(float(damage) * flame_mult(p) * curse_mult(p)))

## Storm chain lightning: arcs from a struck enemy to the 2
## nearest other living enemies within relic_storm_radius.
## Shared by the ShieldBoomerang's hits and the Tempest
## Counter parry. Cinder Disc synergy: chain targets also burn
## for cinder_disc_chain_fire_damage. Arc visuals ride the
## owner's storm_arc signal (VFX subscribes; gameplay never draws).
static func storm_chain(p, primary) -> void:
	if p == null or p.relics == null:
		return
	if not p.relics.has(RelicState.STORM_BOOMERANG):
		return
	var dmg: int = p.cfg.relic_storm_damage
	if p.relics.has_synergy(RelicState.CINDER_DISC):
		dmg += p.cfg.cinder_disc_chain_fire_damage
	var origin: Vector3 = primary.global_position
	var cands: Array = []
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if e == primary or e.get("dead") == true:
			continue
		var d: float = origin.distance_to(e.global_position)
		if d <= p.cfg.relic_storm_radius:
			cands.append([d, e])
	cands.sort_custom(func(a, b) -> bool: return a[0] < b[0])
	for i in mini(2, cands.size()):
		var t = cands[i][1]
		p.notify_storm_arc(origin + Vector3(0, 1.0, 0), t.global_position + Vector3(0, 1.0, 0))
		if t.take_hit(dmg, origin, {"heavy": false, "plunge": false}):
			PlayerCombat.reward_kill(p, t)

## Tempest Counter (Phase C): a perfect parry answers with the
## storm chain, arcing off the parried attacker (who is only
## staggered, never chain-damaged) to its nearest allies.
static func tempest_counter(p, from_pos: Vector3) -> void:
	if p.relics == null or not p.relics.has_synergy(RelicState.TEMPEST_COUNTER):
		return
	var primary = null
	var best: float = 3.2
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if e.get("dead") == true:
			continue
		var d: float = e.global_position.distance_to(from_pos)
		if d <= best:
			best = d
			primary = e
	if primary != null:
		storm_chain(p, primary)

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
	# Cinder Quake synergy: the plunge also leaves burning
	# ground that keeps cooking whatever stands in it.
	if p.relics.has_synergy(RelicState.CINDER_QUAKE):
		var burn := BurningGroundRing.new()
		burn.setup(p, r, p.cfg.cinder_quake_tick_damage,
				p.cfg.cinder_quake_tick_seconds, p.cfg.cinder_quake_duration)
		p.get_parent().add_child(burn)
		burn.global_position = p.global_position + Vector3(0, 0.12, 0)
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

## Tint one mesh. Idempotence is read off the LIVE material,
## not a meta flag: hero_anim._apply_tier replaces material
## overrides wholesale on every armor change, and a meta flag
## would swear the tint survived when it did not (the Quake
## legs lost their glow exactly that way). The duplicate keeps
## the source material's next_pass, so the Fresnel rim lives.
static func _tint(mesh: MeshInstance3D, color: Color, energy: float) -> void:
	if mesh == null:
		return
	var cur: Material = mesh.material_override
	if cur is StandardMaterial3D and (cur as StandardMaterial3D).emission_enabled \
			and (cur as StandardMaterial3D).emission.is_equal_approx(color):
		return
	var m: Material = mesh.get_active_material(0)
	if m is StandardMaterial3D:
		var d: StandardMaterial3D = (m as StandardMaterial3D).duplicate() as StandardMaterial3D
		d.emission_enabled = true
		d.emission = color
		d.emission_energy_multiplier = energy
		mesh.material_override = d

static func _tint_tree(root: Node, color: Color, energy: float) -> void:
	if root == null:
		return
	for n in root.find_children("", "MeshInstance3D", true, false):
		_tint(n as MeshInstance3D, color, energy)

static func apply_visuals(p: Node) -> void:
	if p.relics == null or p.body_pivot == null:
		return
	var visual: Node = p.body_pivot.get_node_or_null("Visual")
	if visual == null:
		return
	# Targets are the VISIBLE bone-follow meshes. The KayKit
	# built-in weapons this used to tint (1H_Sword, Badge_Shield
	# & friends) are hidden by hero_anim - tinting them was the
	# "no visual difference" relic bug.
	if p.relics.has("flameblade"):
		_tint_tree(visual.get_node_or_null("SwordMesh"), Color(1.0, 0.42, 0.08), 1.1)
		_add_embers(visual)
	if p.relics.has("storm_boomerang"):
		_tint_tree(visual.get_node_or_null("ShieldMesh"), Color(0.45, 0.8, 1.0), 0.85)
	if p.relics.has("quake_plunge"):
		_tint(_find_mesh(visual, "Knight_LegLeft"), Color(0.9, 0.58, 0.14), 0.5)
		_tint(_find_mesh(visual, "Knight_LegRight"), Color(0.9, 0.58, 0.14), 0.5)
	if p.relics.has("glass_ember"):
		# The curse shows: the Ember Core burns a deep, angry red.
		_tint(_find_mesh(visual, "EmberCore"), Color(0.9, 0.12, 0.08), 1.3)

static func _add_embers(visual: Node) -> void:
	var host: Node = visual.get_node_or_null("SwordMesh")
	if host == null:
		return
	if host.get_node_or_null("FlameEmbers") != null:
		return
	# hero_anim._ignite_sword hangs its own flame on the same
	# mesh - one particle system per sword, never two.
	for c in host.get_children():
		if c is CPUParticles3D:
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
