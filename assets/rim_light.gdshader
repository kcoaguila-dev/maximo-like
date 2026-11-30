shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back;

// Storybook fresnel rim: cool moonlit edge light that separates
// characters from the dark valley. Applied as a material next_pass
// by rim_light.gd on the hero and every enemy.
uniform vec4 rim_color : source_color = vec4(0.45, 0.55, 1.0, 1.0);
uniform float rim_power = 3.0;
uniform float rim_strength = 0.55;

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = rim_color.rgb * fres * rim_strength;
	ALPHA = fres * rim_strength;
}
