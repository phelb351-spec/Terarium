shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.7 — MOTTLED PRINT 3 ("The hero. For now.") LIMESTONE STONE!
// - Soft cloudy painted beige/grey clay patches (NO plastic bowling ball!)
// - Cool slate-violet grounded underside + warm sunlit top-left crown!
// =========================================================================

uniform vec3 stone_hi : source_color = vec3(0.84, 0.79, 0.71);
uniform vec3 stone_mid : source_color = vec3(0.66, 0.61, 0.55);
uniform vec3 stone_patch : source_color = vec3(0.50, 0.47, 0.46);
uniform vec3 stone_base : source_color = vec3(0.32, 0.30, 0.36);

const vec3 SUN_DIR = vec3(0.54, 0.66, 0.52);

varying vec3 v_local_pos;
varying vec3 v_world_normal;
varying float v_lit;

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(v_world_normal, normalize(SUN_DIR));
	v_lit = smoothstep(-0.22, 0.55, ndl);
}

void fragment() {
	// Soft multi-frequency painted limestone mottling (EXACT Print 3 surface texture!)
	vec3 p = v_local_pos;
	float m1 = sin(p.x * 4.5 + sin(p.z * 3.8)) * cos(p.y * 4.2 + sin(p.x * 3.1));
	float m2 = sin(p.z * 8.2 - p.x * 6.4) * cos(p.y * 7.5 + p.z * 5.2);
	float m3 = sin(p.x * 14.0 + p.y * 11.0 - p.z * 12.0) * 0.5 + 0.5;
	float mott = clamp(0.5 + m1 * 0.32 + m2 * 0.18 + (m3 - 0.5) * 0.12, 0.0, 1.0);

	vec3 col = mix(stone_patch, stone_mid, smoothstep(0.18, 0.56, mott));
	col = mix(col, stone_hi, smoothstep(0.52, 0.88, mott));

	// Soft cool-lavender grass occlusion wrapping underneath
	float hemi = smoothstep(-0.70, 0.35, v_world_normal.y);
	col = mix(stone_base, col, hemi);

	float shade = mix(0.56, 1.08, v_lit);
	vec3 tint = mix(vec3(0.70, 0.75, 0.92), vec3(1.05, 1.01, 0.89), v_lit);
	ALBEDO = clamp(col * shade * tint, vec3(0.0), vec3(1.0));
}
