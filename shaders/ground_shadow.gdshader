shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, blend_mix, cull_disabled;

// =========================================================================
// TERARIUM v0.9 PASS 3 — VISIBLE SUN-ALIGNED DIRECTIONAL GROUND SHADOWS
// =========================================================================

uniform vec4 shadow_color : source_color = vec4(0.11, 0.34, 0.34, 0.44);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float soft = 1.0 - smoothstep(0.24, 1.0, d);
	ALBEDO = shadow_color.rgb;
	ALPHA = soft * soft * shadow_color.a;
}
