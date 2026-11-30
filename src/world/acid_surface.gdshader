shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Swirling toxic bog: layered domain-warped fbm (two fields rotating
// against each other) over a murky emerald base, with cellular bubble
// rings + hot cores and a darker murky rim. No directional bands.
// WebGL2-safe: procedural hash noise only, no textures.
uniform vec3 base_color : source_color = vec3(0.016, 0.115, 0.055);
uniform vec3 deep_color : source_color = vec3(0.004, 0.048, 0.026);
uniform vec3 glow_color : source_color = vec3(0.30, 1.0, 0.38);
uniform float uv_scale = 22.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV * uv_scale;
	float t = TIME * 0.14;
	// Domain warp: two noise fields drifting in opposite directions
	// fold the surface into slow swirls instead of stripes.
	vec2 warp = vec2(fbm(uv * 0.55 + vec2(t, -t * 0.7)),
			fbm(uv * 0.55 + vec2(-t * 0.8, t) + 4.7));
	float n = fbm(uv * 0.8 + warp * 2.6 + vec2(t * 0.6, -t * 0.4));
	vec3 col = mix(deep_color, base_color, smoothstep(0.25, 0.75, n));
	// Bubbling hotspots: ring + core masks from a second warped field.
	float bub = fbm(uv * 1.9 - warp * 1.5 + vec2(-t * 0.9, t * 0.5));
	float rings = smoothstep(0.60, 0.70, bub) * smoothstep(0.86, 0.74, bub);
	float cores = smoothstep(0.78, 0.92, bub);
	col += glow_color * (rings * 0.5 + cores * 0.85);
	// Murky shore: darken toward the rim (the disc cap UV is radial).
	float rim = length(UV - vec2(0.5)) * 2.0;
	col = mix(col, deep_color * 0.7, smoothstep(0.78, 1.0, rim) * 0.6);
	ALBEDO = col;
	EMISSION = col * (0.35 + rings * 0.3 + cores * 0.8);
	ROUGHNESS = 0.4;
}
