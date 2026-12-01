class_name KeyGlyph
extends Control
## A golden key drawn in the HUD's vector style (bow ring,
## shaft, two teeth). Used by the key-required prompt; HudArt
## paints the same glyph through the shared static routine
## for the top-left key indicator, so both read as one key.

## Paint a key centered at c on any CanvasItem. s is the
## overall width of the glyph (~26 px in the HUD cluster,
## ~36 px in the prompt).
static func paint(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	# Bow: a ring with a bright core.
	ci.draw_arc(c + Vector2(-0.30 * s, 0.0), 0.20 * s, 0.0, TAU, 28, col, 2.4)
	ci.draw_circle(c + Vector2(-0.30 * s, 0.0), 0.07 * s, col)
	# Shaft.
	ci.draw_line(c + Vector2(-0.12 * s, 0.0), c + Vector2(0.44 * s, 0.0), col, 2.8)
	# Teeth: a short and a long drop at the shaft's end.
	ci.draw_line(c + Vector2(0.27 * s, 0.0), c + Vector2(0.27 * s, 0.17 * s), col, 2.4)
	ci.draw_line(c + Vector2(0.44 * s, 0.0), c + Vector2(0.44 * s, 0.27 * s), col, 2.4)

func _draw() -> void:
	paint(self, size * 0.5, size.x * 0.95, Color(0.98, 0.80, 0.30))
