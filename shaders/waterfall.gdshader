shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

// =========================================================================
// TERARIUM v0.4 — SILKY PRINT 1 WATERFALL CASCADE SHADER
// - Smoothly feathered top & side edges (ZERO hard horizontal white seam!)
// - Vibrant sky-turquoise cascading streaks + soft rounded plunge mist!
// =========================================================================

uniform vec3 water_top : source_color = vec3(0.32, 0.76, 0.96);
uniform vec3 water_mid : source_color = vec3(0.48, 0.86, 0.99);
uniform vec3 foam_col : source_color = vec3(0.97, 0.995, 1.0);

void fragment() {
	vec2 uv = UV;
	// Animated vertical cascading foam ribbons
	float s1 = sin(uv.x * 26.0 + sin(uv.y * 5.0 - TIME * 4.5) * 0.9) * 0.5 + 0.5;
	float s2 = sin(uv.x * 48.0 - TIME * 0.8 + uv.y * 9.0) * 0.5 + 0.5;
	float streak_wave = sin(uv.y * 18.0 - TIME * 7.5 + uv.x * 8.0) * 0.5 + 0.5;
	float streaks = smoothstep(0.55, 0.90, s1 * 0.60 + s2 * 0.40) * (0.45 + 0.55 * streak_wave);

	// Soft crest foam just below rounded lip (NO harsh sharp edge line!)
	float crest_foam = smoothstep(0.02, 0.14, uv.y) * (1.0 - smoothstep(0.14, 0.30, uv.y)) * 0.58;
	// Frothy undulating plunge mist at the bottom
	float mist_wob = sin(uv.x * 20.0 + TIME * 3.5) * 0.04;
	float plunge_foam = smoothstep(0.72 + mist_wob, 0.96, uv.y) * 0.92;

	float foam = clamp(streaks * 0.62 + crest_foam + plunge_foam, 0.0, 1.0);
	vec3 base = mix(water_top, water_mid, smoothstep(0.10, 0.85, uv.y));
	ALBEDO = mix(base, foam_col, foam);

	// Feather top lip & left/right edges into the river and rocks smoothly!
	float top_fade = smoothstep(0.0, 0.08, uv.y);
	float side_fade = smoothstep(0.0, 0.12, uv.x) * (1.0 - smoothstep(0.88, 1.0, uv.x));
	ALPHA = clamp(mix(0.76, 0.96, foam) * top_fade * side_fade, 0.0, 1.0);
}
