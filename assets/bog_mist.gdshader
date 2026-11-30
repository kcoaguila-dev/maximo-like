shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;

// Acid Bog mist (Phase D): a soft emerald cloud sampled from the
// shared flame_soft blob, drifting on TIME so the stage needs no
// per-frame code. Each quad gets a `seed` so the handful of layers
// never move in lockstep. Alpha stays low — this is atmosphere
// over a lethal floor, never a screen over it.

uniform sampler2D soft_tex : source_color, filter_linear_mipmap;
uniform vec4 mist_color : source_color = vec4(0.36, 0.95, 0.55, 1.0);
uniform float seed = 0.0;
uniform float alpha : hint_range(0.0, 0.4) = 0.13;
uniform float drift_speed = 0.010;

void fragment() {
	vec2 drift = vec2(TIME * drift_speed * (0.7 + seed * 0.13),
			TIME * drift_speed * 0.6 * sin(seed * 7.0));
	vec2 uv = UV * vec2(1.6, 1.6) + vec2(seed * 3.17, seed * 1.71) + drift;
	float blob = texture(soft_tex, uv).a;
	// Edge falloff keeps the quad's rectangle invisible.
	float edge = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x)
			* smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.65, UV.y);
	ALBEDO = mist_color.rgb;
	ALPHA = blob * edge * alpha;
}
