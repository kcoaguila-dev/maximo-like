shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

// Slash arc (Phase D): a swept crescent with a hot leading edge.
// UV.x runs along the sweep (0 = trailing tail, 1 = leading edge),
// UV.y across the band (0 = inner radius, 1 = outer). CombatVfx
// drives `fade` 1 -> 0 over the arc's life; as it falls, the
// dissolve front eats the band from the tail forward, so the arc
// reads as a swing that happened, not a fading sticker.

uniform vec4 arc_color : source_color = vec4(0.92, 0.95, 1.0, 0.9);
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float sweep = UV.x;
	float radial = UV.y;
	// Swept dissolve: the tail vanishes first as fade drops.
	float front = (1.0 - fade) * 1.15;
	float dissolve = smoothstep(front, front + 0.18, sweep);
	// Soft inner/outer rims so the band has no hard silhouette.
	float rim = smoothstep(0.0, 0.30, radial) * smoothstep(1.0, 0.70, radial);
	// Hot leading edge: near-white and overbright at the front.
	float hot = pow(sweep, 3.0);
	vec3 col = mix(arc_color.rgb, vec3(1.0, 0.98, 0.92), hot * 0.85);
	ALBEDO = col * (1.15 + hot * 1.7);
	ALPHA = arc_color.a * fade * dissolve * rim * (0.30 + 0.70 * sweep);
}
