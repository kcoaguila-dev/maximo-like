class_name EnemyTelegraph
extends RefCounted
## Enemy telegraph + wound presentation (Phase E split of
## enemy_base.gd): the windup glint ramp, the hit-flash, and
## the diegetic low-HP wound. Static helpers taking the enemy;
## EnemyBase keeps delegating wrappers with the original
## names, and the glint color still comes from the enemy's
## own telegraph_color() so the Warden's override applies.

## Telegraph: a crisp weapon/eye glint ramps while winding up.
## No body scale swell — the rubber-balloon pulse lied about the
## enemy's real silhouette (and stomped authored instance
## scales like the Warden's 1.45x).
static func apply(e, progress: float) -> void:
	e._telegraph_on = true
	for mi in e._telegraph_meshes:
		var m: StandardMaterial3D = mi.material_override
		if m:
			m.emission_enabled = true
			m.emission = e.telegraph_color()
			m.emission_energy_multiplier = 0.4 + 1.2 * progress

static func clear(e) -> void:
	if not e._telegraph_on:
		return
	e._telegraph_on = false
	for mi in e._telegraph_meshes:
		var m: StandardMaterial3D = mi.material_override
		if m:
			m.emission_enabled = false

## Hit-flash: meshes go bright white for 0.08 s (albedo only, so the
## windup telegraph's emission channel is untouched).
static func flash(e) -> void:
	e._flash_left = 0.08
	for mi in e._telegraph_meshes:
		if mi.material_override:
			mi.material_override.albedo_color = Color(1, 1, 1)

## Diegetic wound: at <= 50% HP the albedo the hit-flash restores to is
## darkened and any decorative mesh drops — the body tells the damage.
static func apply_wound(e) -> void:
	for mi in e._telegraph_meshes:
		if mi.material_override and e._base_albedos.has(mi):
			e._base_albedos[mi] = e._base_albedos[mi] * Color(0.55, 0.5, 0.5)
			if e._flash_left <= 0.0:
				mi.material_override.albedo_color = e._base_albedos[mi]
	var decor: Node = e.get_node_or_null("Decor")
	if decor:
		decor.hide()
