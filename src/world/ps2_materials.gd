class_name Ps2Materials
extends RefCounted
## Procedural PS2 stone: crisp 128x128 textures generated in code (zero
## PNG assets), nearest-neighbor filtered and triplanar-mapped so CSG
## floors and walls tile cleanly with no stretching. Deterministic seed.

const SIZE: int = 128

static func flagstone_material() -> StandardMaterial3D:
	return _material(_flagstone_image(), 0.92)

static func brick_material() -> StandardMaterial3D:
	return _material(_brick_image(), 0.95)

static func _material(img: Image, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.25, 0.25, 0.25)
	m.roughness = rough
	m.metallic = 0.0
	return m

static func apply_to_stage(root: Node) -> void:
	var floor_m := flagstone_material()
	var wall_m := brick_material()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is CSGBox3D:
			(n as CSGBox3D).material = wall_m if n.name.begins_with("Wall") else floor_m

static func _flagstone_image() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	var mortar := Color(0.10, 0.10, 0.12)
	var cell: int = 32
	for gy in 4:
		for gx in 4:
			var shade: float = 0.20 + rng.randf_range(-0.03, 0.035)
			var base := Color(shade, shade + 0.008, shade + 0.045)
			for y in cell:
				for x in cell:
					var px: int = gx * cell + x
					var py: int = gy * cell + y
					if x < 2 or y < 2:
						img.set_pixel(px, py, mortar)
						continue
					var c: Color = base
					var r: float = rng.randf()
					if r < 0.05:
						c = base.darkened(0.35)
					elif r < 0.08:
						c = Color(0.13, 0.2, 0.1)  # moss speckle
					elif r < 0.11:
						c = base.lightened(0.25)
					img.set_pixel(px, py, c)
	return img

static func _brick_image() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var mortar := Color(0.07, 0.07, 0.09)
	var row_h: int = 16
	var brick_w: int = 42
	for py in SIZE:
		var row: int = py / row_h
		var off: int = (brick_w / 2) if row % 2 == 1 else 0
		for px in SIZE:
			if py % row_h < 2 or (px + off) % brick_w < 2:
				img.set_pixel(px, py, mortar)
				continue
			var shade: float = 0.145 + rng.randf_range(-0.02, 0.025)
			var c := Color(shade, shade + 0.004, shade + 0.03)
			if rng.randf() < 0.04:
				c = c.darkened(0.4)
			img.set_pixel(px, py, c)
	return img
