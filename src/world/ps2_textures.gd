class_name Ps2Textures
extends RefCounted
## Procedural 128x128 PS2 texture painters for Ps2Materials — one
## painter per biome, deterministic seeds, zero PNG assets. Split out
## of ps2_materials.gd to keep both files under the size cap.

const SIZE: int = 128

static func brick_image() -> Image:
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

static func cliff_image() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var band: int = 9
	for py in SIZE:
		var strata: float = 0.5 + 0.5 * sin(float(py / band) * 1.7)
		for px in SIZE:
			var n: float = rng.randf_range(-0.02, 0.02)
			var s: float = 0.105 + 0.05 * strata + n
			var c := Color(s * 0.92, s * 0.82, s * 1.45)
			if (px + py * 3) % 47 == 0:
				c = c.darkened(0.45)
			elif rng.randf() < 0.006:
				c = Color(0.32, 0.36, 0.26)
			img.set_pixel(px, py, c)
	return img

static func grass_image() -> Image:  # deep mossy turf + soil speckle
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for py in SIZE:
		for px in SIZE:
			var r: float = rng.randf()
			var c: Color
			if r < 0.16:
				c = Color(0.07, 0.09, 0.04)  # bare dark soil
			elif r < 0.24:
				c = Color(0.16, 0.26, 0.09)  # pale moss highlight
			else:
				var g: float = 0.13 + rng.randf_range(-0.03, 0.04)
				c = Color(g * 0.55, g, g * 0.38)
			if (px * 7 + py * 13) % 89 == 0:
				c = Color(0.23, 0.3, 0.13)  # single lit blade cluster
			img.set_pixel(px, py, c)
	return img

static func cobble_image() -> Image:  # warm weathered cobbles
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var gap := Color(0.09, 0.08, 0.07)
	var cell: int = 32
	for gy in 4:
		for gx in 4:
			var warm: float = 0.30 + rng.randf_range(-0.04, 0.04)
			var base := Color(warm, warm * 0.92, warm * 0.76)
			for y in cell:
				for x in cell:
					var px: int = gx * cell + x
					var py: int = gy * cell + y
					var edge: bool = x < 3 or y < 3 or x > cell - 4 or y > cell - 4
					if edge:
						img.set_pixel(px, py, gap)
						continue
					var c: Color = base
					var r: float = rng.randf()
					if r < 0.06:
						c = base.darkened(0.3)
					elif r < 0.09:
						c = Color(0.14, 0.2, 0.1)  # moss in the joints
					img.set_pixel(px, py, c)
	return img

static func timber_image() -> Image:  # aged dark planks + grain
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	var plank_h: int = 32
	for py in SIZE:
		var plank: int = py / plank_h
		for px in SIZE:
			if py % plank_h < 2:
				img.set_pixel(px, py, Color(0.05, 0.04, 0.03))
				continue
			var b: float = 0.16 + 0.02 * sin(float(px) * 0.11 + float(plank) * 2.0) + rng.randf_range(-0.015, 0.015)
			var c := Color(b * 1.25, b * 0.88, b * 0.55)
			if (px + plank * 37) % 61 == 0:
				c = Color(0.06, 0.05, 0.04)  # nail / knot
			img.set_pixel(px, py, c)
	return img
