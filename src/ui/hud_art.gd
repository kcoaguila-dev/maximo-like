extends Control
## Borderless gothic HUD art (drawn, no panel): Ember Core medallion,
## armor hearts (tier-colored; Kazuo asked for hearts over diamond
## pips, 2026-11-30 23:29), tapered sapphire shield bar, gold throw
## chevrons, slim spirit bar, coin + serif numeral. State is pushed
## in by hud.gd from player signals — this control only draws.

const FONT := preload("res://assets/fonts/Cinzel-Bold.ttf")
const IRON := Color(0.10, 0.10, 0.13)
const IRON_LINE := Color(0.48, 0.45, 0.52)
const INNER := Color(0.06, 0.06, 0.09)
const DARK := Color(0.13, 0.13, 0.17)
const GOLD := Color(0.98, 0.80, 0.30)
const SAPPHIRE := Color(0.30, 0.55, 0.98)
const BROKEN := Color(0.45, 0.45, 0.52)
const CYAN := Color(0.35, 0.90, 0.95)
const GEM_COLORS: Array = [Color(0.35, 0.35, 0.40), Color(1.0, 0.55, 0.18),
		Color(0.85, 0.90, 1.0), Color(1.0, 0.82, 0.32)]

var tier: int = 2
var hp: int = 2
var shield_frac: float = 1.0
var shield_broken: bool = false
var throw_full: int = 3
var throw_half: bool = false
var spirit_frac: float = 0.0
var gold: int = 0
var lives: int = 3
var relics: Array = []
var _pulse: float = 0.0

func _process(delta: float) -> void:
	_pulse += delta
	queue_redraw()

## 1 HP danger vignette (Phase B): at BOXERS tier the screen
## edges breathe crimson. Alpha is a pure function of the pulse
## clock so headless tests can assert it without a canvas.
func low_hp_vignette_alpha() -> float:
	if tier != 1 or hp > 1:  # ArmorState.Tier.BOXERS == 1
		return 0.0
	return 0.30 + 0.18 * sin(_pulse * 5.0)

func _vignette() -> void:
	var a: float = low_hp_vignette_alpha()
	if a <= 0.0:
		return
	# The vignette frames the SCREEN, not this control: HudArt is
	# a small badge cluster in the corner (294x152 at 1.25x), and
	# drawing to its own rect boxed the crimson into the corner
	# (caught by the Phase D capture pass). Map the viewport
	# rect into local draw space and band around that.
	var inv: Transform2D = get_global_transform().affine_inverse()
	var r: Rect2 = Rect2(inv * Vector2.ZERO, inv * get_viewport_rect().size - inv * Vector2.ZERO)
	var crimson := Color(0.85, 0.08, 0.12)
	var steps: int = 6
	var band: float = 46.0
	for i in steps:
		var f: float = float(i) / float(steps)
		var ca: Color = Color(crimson, a * (1.0 - f) * 0.55)
		var inset: float = band * f
		var w: float = band / float(steps) + 1.0
		var o: Vector2 = r.position + Vector2(inset, inset)
		var s: Vector2 = r.size - Vector2(inset * 2.0, inset * 2.0)
		draw_rect(Rect2(o, Vector2(s.x, w)), ca)
		draw_rect(Rect2(o + Vector2(0, s.y - w), Vector2(s.x, w)), ca)
		draw_rect(Rect2(o, Vector2(w, s.y)), ca)
		draw_rect(Rect2(o + Vector2(s.x - w, 0), Vector2(w, s.y)), ca)

func _draw() -> void:
	_vignette()
	_medallion(Vector2(40, 40))
	for i in 3:
		_heart(Vector2(88 + i * 28, 27), i < hp)
	_bar(Vector2(84, 47), shield_frac)
	for i in 3:
		_chevron(Vector2(94 + i * 28, 79), i < throw_full,
				i == throw_full and throw_half)
	_spirit(Vector2(14, 102))
	_coin(Vector2(22, 124))
	_lives(Vector2(122, 124))
	for i in relics.size():
		_relic_badge(Vector2(24 + i * 30, 156), str(relics[i]))

## Life counter beside the gold: a tiny ivory skull crest + xN.
func _lives(c: Vector2) -> void:
	draw_circle(c, 7.0, Color(0.92, 0.90, 0.84))
	draw_rect(Rect2(c + Vector2(-4.5, 4.0), Vector2(9, 5)), Color(0.92, 0.90, 0.84))
	draw_circle(c + Vector2(-2.8, -0.5), 1.7, INNER)
	draw_circle(c + Vector2(2.8, -0.5), 1.7, INNER)
	draw_string(FONT, c + Vector2(11, 6), "x%d" % lives,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17, Color(0.92, 0.90, 0.84))

## Acquired-relic badges under the gold counter: a dark plaque
## with a glowing glyph (flame / bolt / quake rings).
func _relic_badge(c: Vector2, relic_id: String) -> void:
	draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), INNER)
	draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), IRON_LINE, false, 1.2)
	match relic_id:
		"flameblade":
			var pts := PackedVector2Array([c + Vector2(0, -8), c + Vector2(4.5, -1),
					c + Vector2(6, 4), c + Vector2(3, 8), c + Vector2(-3, 8),
					c + Vector2(-6, 4), c + Vector2(-4.5, -1)])
			draw_colored_polygon(pts, Color(1.0, 0.55, 0.15))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, 0), c + Vector2(2.5, 4),
					c + Vector2(0, 7), c + Vector2(-2.5, 4)]), Color(1.0, 0.85, 0.35))
		"storm_boomerang":
			var pts := PackedVector2Array([c + Vector2(2, -8), c + Vector2(-4, 1),
					c + Vector2(-0.5, 1), c + Vector2(-2, 8), c + Vector2(4, -1),
					c + Vector2(0.5, -1)])
			draw_colored_polygon(pts, Color(0.45, 0.92, 1.0))
		"quake_plunge":
			draw_arc(c, 4.0, 0.0, TAU, 20, Color(0.95, 0.65, 0.25), 1.6)
			draw_arc(c, 7.5, 0.0, TAU, 24, Color(0.95, 0.65, 0.25, 0.6), 1.4)
			draw_line(c + Vector2(0, -3), c + Vector2(0, 3), Color(0.95, 0.65, 0.25), 1.6)

func _medallion(c: Vector2) -> void:
	var gem: Color = GEM_COLORS[tier]
	var glow_a: float = 0.30 + (0.18 * sin(_pulse * 4.5) if tier == 1 else 0.0)
	draw_circle(c, 27.0, Color(gem, glow_a))
	draw_circle(c, 30.0, IRON)
	draw_arc(c, 30.0, 0.0, TAU, 48, IRON_LINE, 2.5)
	draw_arc(c, 24.5, 0.0, TAU, 40, Color(IRON_LINE, 0.5), 1.0)
	for a in [0.78, 2.36, 3.93, 5.50]:
		draw_circle(c + Vector2(cos(a), sin(a)) * 30.0, 2.0, IRON_LINE)
	draw_circle(c, 22.0, INNER)
	var pts := PackedVector2Array([c + Vector2(0, -16), c + Vector2(11, -5),
			c + Vector2(6, 11), c + Vector2(0, 15), c + Vector2(-6, 11),
			c + Vector2(-11, -5)])
	draw_colored_polygon(pts, gem)
	draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[5]]),
			Color(1, 1, 1, 0.30))
	draw_line(pts[0], pts[3], Color(0, 0, 0, 0.25), 1.0)

## One HP heart, sampled from the classic heart curve. Lit hearts
## wear the armor tier's gem color (ember orange / silver / gold),
## so the tier read the old pips carried survives the shape change.
func _heart(c: Vector2, lit: bool) -> void:
	var pts := PackedVector2Array()
	var s: float = 0.66
	for i in 28:
		var t: float = TAU * float(i) / 28.0
		var x: float = 16.0 * pow(sin(t), 3.0)
		var y: float = 13.0 * cos(t) - 5.0 * cos(2.0 * t) \
				- 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(c + Vector2(x * s, -y * s + 1.5))
	if lit:
		draw_colored_polygon(pts, GEM_COLORS[tier])
		draw_circle(c + Vector2(-3.5, -4.0), 2.4, Color(1, 1, 1, 0.40))
	else:
		draw_colored_polygon(pts, DARK)
	pts.append(pts[0])
	draw_polyline(pts, IRON_LINE, 1.2)

func _bar(o: Vector2, frac: float) -> void:
	var full := PackedVector2Array([o, o + Vector2(168, 1.5),
			o + Vector2(180, 7), o + Vector2(168, 12.5), o + Vector2(0, 14)])
	draw_colored_polygon(full, DARK)
	if frac > 0.01:
		var w: float = 180.0 * frac
		draw_colored_polygon(PackedVector2Array([o, o + Vector2(w - 12, 1.5),
				o + Vector2(w, 7), o + Vector2(w - 12, 12.5), o + Vector2(0, 14)]),
				BROKEN if shield_broken else SAPPHIRE)
	if shield_broken:
		for pts in [[Vector2(30, 1), Vector2(36, 6), Vector2(31, 13)],
				[Vector2(95, 2), Vector2(90, 7), Vector2(97, 12)]]:
			var line := PackedVector2Array()
			for q in pts:
				line.append(o + q)
			draw_polyline(line, Color(0.05, 0.05, 0.07), 1.4)
	full.append(full[0])
	draw_polyline(full, IRON_LINE, 1.2)

func _chevron(c: Vector2, full: bool, half: bool) -> void:
	var pts := PackedVector2Array([c + Vector2(-12, -7), c + Vector2(0, 2),
			c + Vector2(12, -7), c + Vector2(12, -2), c + Vector2(0, 7),
			c + Vector2(-12, -2)])
	if full:
		draw_circle(c, 11.0, Color(GOLD, 0.22))
		draw_colored_polygon(pts, GOLD)
	elif half:
		draw_colored_polygon(pts, GOLD.darkened(0.45))
	else:
		draw_colored_polygon(pts, DARK)
		pts.append(pts[0])
		draw_polyline(pts, Color(IRON_LINE, 0.6), 1.0)

func _spirit(o: Vector2) -> void:
	draw_rect(Rect2(o, Vector2(180, 6)), DARK)
	if spirit_frac > 0.01:
		draw_rect(Rect2(o, Vector2(180.0 * spirit_frac, 6)), CYAN)
	draw_rect(Rect2(o, Vector2(180, 1.2)), Color(1, 1, 1, 0.18))

func _coin(c: Vector2) -> void:
	draw_circle(c, 8.0, Color(0.80, 0.60, 0.18))
	draw_circle(c, 5.5, GOLD)
	draw_arc(c, 8.0, 0.0, TAU, 24, Color(0.55, 0.40, 0.10), 1.2)
	draw_string(FONT, Vector2(38, 130), str(gold), HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, 19, Color(0.96, 0.83, 0.42))
