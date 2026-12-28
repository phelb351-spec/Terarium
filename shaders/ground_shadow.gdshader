shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, blend_mix;

// Terrain-conforming soft Ghibli tree & boulder contact shadow (NO clipping / NO glow!)
uniform vec4 shadow_color : source_color = vec4(0.08, 0.24, 0.28, 0.34);

void fragment() {
	float d = length((UV - 0.5) * 2.0);
	float a = clamp(1.0 - d, 0.0, 1.0);
	ALBEDO = shadow_color.rgb;
	ALPHA = a * a * shadow_color.a;
}
