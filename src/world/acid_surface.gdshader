shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Deep toxic emerald with slow-scrolling lime ripple veins (WebGL2-safe).
uniform vec3 base_color : source_color = vec3(0.035, 0.212, 0.11);
uniform vec3 vein_color : source_color = vec3(0.24, 1.0, 0.42);
uniform float uv_scale = 6.0;

void fragment() {
	vec2 uv = UV * uv_scale;
	uv.x += TIME * 0.03;
	float wave = sin(uv.x * 3.0 + TIME * 0.6 + sin(uv.y * 4.0 - TIME * 0.45) * 1.6);
	float vein = smoothstep(0.72, 0.98, wave);
	vec3 col = mix(base_color, vein_color, vein * 0.85);
	ALBEDO = col;
	EMISSION = col * 0.6;
	ROUGHNESS = 0.35;
}
