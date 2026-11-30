class_name Ps2Materials
extends RefCounted
## PS2 biome palette: five distinct procedural materials (painters in
## ps2_textures.gd), nearest-neighbor + triplanar so CSG geometry tiles
## cleanly. apply_to_stage routes by node-name prefix so outdoor zones
## read as turf + cobble + crag while interiors read as ashlar crypt.
## Roughness (Phase D audit): the KayKit pack props measure
## 0.45-0.6; the CSG set used to sit at 0.9-1.0 and read chalky
## beside them, so the band now runs 0.62-0.85 (grass roughest,
## timber smoothest) with the ordering preserved.

static func grass_earth_material() -> StandardMaterial3D:
	return _material(Ps2Textures.grass_image(), 0.85)

static func cobble_path_material() -> StandardMaterial3D:
	return _material(Ps2Textures.cobble_image(), 0.70)

static func cliff_rock_material() -> StandardMaterial3D:
	return _material(Ps2Textures.cliff_image(), 0.80)

static func crypt_brick_material() -> StandardMaterial3D:
	return _material(Ps2Textures.brick_image(), 0.72)

static func timber_material() -> StandardMaterial3D:
	return _material(Ps2Textures.timber_image(), 0.62)

# Back-compat aliases (older callers/tests).
static func flagstone_material() -> StandardMaterial3D:
	return cobble_path_material()

static func brick_material() -> StandardMaterial3D:
	return crypt_brick_material()

static func cliff_rock() -> StandardMaterial3D:
	return cliff_rock_material()

static func _material(img: Image, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.25, 0.25, 0.25)
	m.roughness = rough
	m.metallic = 0.0
	return m

static func material_for_name(nm: String, mats: Dictionary) -> StandardMaterial3D:
	if nm.begins_with("Cliff"):
		return mats["cliff"]
	if nm.begins_with("Grass") or nm.begins_with("MeadowFloor") or nm.begins_with("MeadowTerrace") or nm.begins_with("Ground"):
		return mats["grass"]
	if nm.begins_with("Wood") or nm.begins_with("Bridge") or nm.begins_with("Catwalk"):
		return mats["timber"]
	if nm.begins_with("Wall") or nm.begins_with("Catacomb") or nm.begins_with("Vault") or nm.begins_with("Undercroft") or nm.begins_with("Crypt"):
		return mats["crypt"]
	return mats["cobble"]

static func apply_to_stage(root: Node) -> void:
	var mats: Dictionary = {
		"grass": grass_earth_material(),
		"cobble": cobble_path_material(),
		"cliff": cliff_rock_material(),
		"crypt": crypt_brick_material(),
		"timber": timber_material(),
	}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is CSGBox3D:
			(n as CSGBox3D).material = material_for_name(n.name, mats)
		elif n is CSGCylinder3D:
			# Cylinders keep authored materials (bronze bell) unless the
			# name routes to a biome (cliff spires, grass mounds).
			var nm: String = n.name
			if nm.begins_with("Cliff") or nm.begins_with("Grass") or nm.begins_with("Wood"):
				(n as CSGCylinder3D).material = material_for_name(nm, mats)
