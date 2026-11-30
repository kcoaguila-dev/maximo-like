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
	var mortar := Color(0.115, 0.115, 0.135)  # soft seam, never a black grid
	var row_h: int = 16
	var brick_w: int = 42
	for py in SIZE:
		var row: int = py / row_h
		var off: int = (brick_w / 2) if row % 2 == 1 else 0
		for px in SIZE:
			if py % row_h < 1 or (px + off) % brick_w < 1:
				img.set_pixel(px, py, mortar)
				continue
			var col_id: int = (px + off) / brick_w
			var shade: float = 0.15 + float((row * 7 + col_id * 13) % 5) * 0.009 + rng.randf_range(-0.012, 0.012)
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

static func grass_image() -> Image:  # rich graveyard turf + dirt patches
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for py in SIZE:
		for px in SIZE:
			var patch: float = sin(float(px) * 0.045 + 1.7) * sin(float(py) * 0.06)
			var r: float = rng.randf()
			var c: Color
			if patch > 0.55 and r < 0.75:
				c = Color(0.09, 0.075, 0.05)  # worn dirt path through the turf
			elif r < 0.10:
				c = Color(0.07, 0.09, 0.04)  # bare dark soil speckle
			elif r < 0.20:
				c = Color(0.19, 0.30, 0.10)  # pale moss highlight
			else:
				var g: float = 0.155 + rng.randf_range(-0.03, 0.05)
				c = Color(g * 0.52, g, g * 0.36)
			if (px * 7 + py * 13) % 89 == 0:
				c = Color(0.25, 0.33, 0.14)  # single lit blade cluster
			img.set_pixel(px, py, c)
	return img

static func cobble_image() -> Image:  # weathered flagstone, soft seams
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var cell: int = 32
	for gy in 4:
		for gx in 4:
			var warm: float = 0.30 + rng.randf_range(-0.055, 0.055)
			var base := Color(warm, warm * 0.92, warm * 0.76)
			var seam: Color = base.darkened(0.30)  # subtle shadow, not black
			for y in cell:
				for x in cell:
					var px: int = (gx * cell + x + (16 if gy % 2 == 1 else 0)) % SIZE
					var py: int = gy * cell + y
					if x < 1 or y < 1:
						img.set_pixel(px, py, seam)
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
