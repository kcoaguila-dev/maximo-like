shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Stage 1 v2 terrain: four tiled stylized textures blended by the
// heightfield's vertex weights (R grass, G dirt, B cobble, A bog tint),
// with rock taking over on steep slopes. Linear + anisotropic filtering
// per the storybook style lock — no nearest-neighbour pixel grids.

uniform sampler2D tex_grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_dirt : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_cobble : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_rock_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float uv_scale : hint_range(0.05, 1.0) = 0.22;
uniform vec3 bog_tint : source_color = vec3(0.55, 0.62, 0.42);

varying vec3 wp;
varying vec4 vcol;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = COLOR;
}

void fragment() {
	vec2 uv = wp.xz * uv_scale;
	vec3 g = texture(tex_grass, uv).rgb;
	vec3 d = texture(tex_dirt, uv).rgb;
	vec3 c = texture(tex_cobble, uv).rgb;
	vec3 r = texture(tex_rock, uv * 0.7).rgb;
	float wsum = max(0.001, vcol.r + vcol.g + vcol.b);
	vec3 base = (g * vcol.r + d * vcol.g + c * vcol.b) / wsum;
	base = mix(base, base * bog_tint * 1.6, vcol.a * 0.55);
	float rock_w = smoothstep(0.30, 0.55, 1.0 - NORMAL.y);
	// Deep indigo-slate crags with real normal relief (the old rock
	// read as washed-out pale lavender plaster).
	r *= vec3(0.80, 0.82, 1.05);
	ALBEDO = mix(base, r, rock_w);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(tex_rock_n, uv * 0.7).rgb, rock_w);
	ROUGHNESS = 1.0;
}
