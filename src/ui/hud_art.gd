extends Control
## Borderless gothic HUD art (drawn, no panel): Ember Core medallion,
## armor hearts (tier-colored; Kazuo asked for hearts over diamond
## pips, 2026-11-30 23:29), tapered sapphire shield bar (notched at
## the throw thresholds - throws spend this same bar), slim spirit
## bar, coin + serif numeral. State is pushed in by hud.gd from
## player signals — this control only draws.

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
## One throw's share of the shield bar (shield_throw_cost /
## shield_max_durability), pushed in by hud.gd from TuningConfig
## on every refresh — the bar's notch ticks sit at multiples of
## this, so a tuning change moves the notches with it.
var shield_throw_frac: float = 1.0 / 3.0
## Soul Weapon charge display (Part 1): whole charges banked,
## progress toward the next, the gauge cap, whether the blade
## is drawn (glow), and the equipped weapon's display name.
var soul_charges: int = 0
var soul_partial: float = 0.0
var soul_max: int = 3
var soul_active: bool = false
var soul_name: String = ""
var gold: int = 0
var lives: int = 3
## Belfry Key indicator: drawn only while the knight carries
## the gate key (hud.gd pushes it in from has_gate_key).
var has_key: bool = false
var key_count: int = 0
var relics: Array = []
var _pulse: float = 0.0

func _process(delta: float) -> void:
	# Perf (2026-12-02): the canvas only ANIMATES at BOXERS
	# tier (danger vignette + medallion glow pulse) or while a
	# soul weapon is active (pulsing charge pips). In every
	# other state the drawing is static and hud.gd's _refresh()
	# already queue_redraw()s on signal changes — so idle
	# frames must not burn a full Canvas redraw at 60 FPS,
	# least of all on single-threaded WebGL2.
	if tier == 1 or soul_active:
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
	_spirit(Vector2(14, 102))
	# Gold + Lives row sits a clear ~20 px below the weapon name
	# (the last meter element, baseline 122): the long SOUL
	# GREATSWORD name can never reach this row again.
	_coin(Vector2(22, 148))
	_lives(Vector2(122, 148))
	if has_key:
		_key_badge(Vector2(198, 148))
	for i in relics.size():
		_relic_badge(Vector2(24 + i * 30, 182), str(relics[i]))

## Belfry Key carried: the golden key glyph + xN at the right
## end of the Gold + Lives row — clear of the lives count
## (ends near x=163) and of the weapon-name row above it
## (baseline 122), so the fixed layout cannot collide again.
func _key_badge(c: Vector2) -> void:
	KeyGlyph.paint(self, c, 26.0, GOLD)
	draw_string(FONT, c + Vector2(16, 6), "x%d" % key_count,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17, Color(0.96, 0.83, 0.42))

## Life counter beside the gold: a tiny ivory skull crest + xN.
func _lives(c: Vector2) -> void:
	draw_circle(c, 7.0, Color(0.92, 0.90, 0.84))
	draw_rect(Rect2(c + Vector2(-4.5, 4.0), Vector2(9, 5)), Color(0.92, 0.90, 0.84))
	draw_circle(c + Vector2(-2.8, -0.5), 1.7, INNER)
	draw_circle(c + Vector2(2.8, -0.5), 1.7, INNER)
	draw_string(FONT, c + Vector2(11, 6), "x%d" % lives,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17, Color(0.92, 0.90, 0.84))

## Every relic id _relic_badge can draw a glyph for. An id
## missing from the match below renders an empty dark plaque —
## the glass_ember bug (2026-12-01 audit) — so run_art asserts
## every earnable relic id is covered here.
const GLYPH_RELICS: Array = ["flameblade", "storm_boomerang", "quake_plunge", "glass_ember"]

## Acquired-relic badges under the gold counter: a dark plaque
## with a glowing glyph (flame / bolt / quake rings / ember).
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
		"glass_ember":
			# The cursed ember: a sharp crimson diamond with a
			# bright core, split by a dark fracture line.
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(5, 0),
					c + Vector2(0, 8), c + Vector2(-5, 0)]), Color(0.85, 0.16, 0.22))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(2.2, 0),
					c + Vector2(0, 4), c + Vector2(-2.2, 0)]), Color(1.0, 0.45, 0.35))
			draw_polyline(PackedVector2Array([c + Vector2(0.8, -7), c + Vector2(-1.2, -1),
					c + Vector2(1.0, 3), c + Vector2(-0.6, 7)]), Color(0.10, 0.02, 0.03), 1.3)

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
	# Throw thresholds (unified durability): subtle notch ticks
	# at each throw's share of the bar — every tick the fill
	# falls past is a throw the shield can no longer afford.
	for f in shield_notch_fracs():
		var nx: float = o.x + 180.0 * f
		draw_line(Vector2(nx, o.y + 2.0), Vector2(nx, o.y + 12.0),
				Color(0.04, 0.05, 0.09, 0.55), 1.2)

## Bar fractions where _bar draws its throw-notch ticks: the
## multiples of shield_throw_frac below a full bar. Pure, so
## headless tests can assert the tuning-derived positions.
func shield_notch_fracs() -> Array:
	var out: Array = []
	if shield_throw_frac <= 0.01:
		return out
	var i: int = 1
	while i * shield_throw_frac < 0.99:
		out.append(i * shield_throw_frac)
		i += 1
	return out

## Soul charges as notched pips (Part 1): one segment per
## charge on the old spirit bar's footprint, a partial fill
## creeping through the next segment, and the equipped
## weapon's name beneath. Drawn, the pips burn bright and
## pulse — the stance reads at a glance.
func _spirit(o: Vector2) -> void:
	var total_w: float = 180.0
	var gap: float = 6.0
	var n: int = maxi(soul_max, 1)
	var seg: float = (total_w - gap * float(n - 1)) / float(n)
	for i in n:
		var x: float = o.x + float(i) * (seg + gap)
		var r := Rect2(Vector2(x, o.y), Vector2(seg, 7))
		draw_rect(r, DARK)
		var fill: float = 1.0 if i < soul_charges else (soul_partial if i == soul_charges else 0.0)
		if fill > 0.01:
			var col: Color = CYAN
			if soul_active:
				col = Color(0.65, 0.97, 1.0) * (1.15 + 0.25 * sin(_pulse * 6.0))
			draw_rect(Rect2(r.position, Vector2(seg * fill, 7)), col)
		draw_rect(r, Color(IRON_LINE, 0.55), false, 1.0)
	if soul_name != "":
		var nc: Color = Color(0.55, 0.92, 1.0) if soul_active else Color(0.62, 0.66, 0.74)
		draw_string(FONT, o + Vector2(0, 20), soul_name,
				HORIZONTAL_ALIGNMENT_RIGHT, total_w, 12, nc)

func _coin(c: Vector2) -> void:
	draw_circle(c, 8.0, Color(0.80, 0.60, 0.18))
	draw_circle(c, 5.5, GOLD)
	draw_arc(c, 8.0, 0.0, TAU, 24, Color(0.55, 0.40, 0.10), 1.2)
	draw_string(FONT, Vector2(38, 154), str(gold), HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, 19, Color(0.96, 0.83, 0.42))
