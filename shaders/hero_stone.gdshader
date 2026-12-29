shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.9 — MATTE PRINT 3 LIMESTONE HERO STONE w/ WARM SUNLIGHT
// - Unified SUN_DIR + soft sunlit crown + cool lavender-grey underside!
// =========================================================================

uniform vec3 stone_hi : source_color = vec3(0.84, 0.80, 0.72);
uniform vec3 stone_mid : source_color = vec3(0.68, 0.64, 0.58);
uniform vec3 stone_patch : source_color = vec3(0.52, 0.49, 0.47);
uniform vec3 stone_base : source_color = vec3(0.36, 0.35, 0.42);

const vec3 SUN_DIR = vec3(0.68, 0.62, 0.38);

varying vec3 v_local_pos;
varying vec3 v_world_normal;
varying float v_lit;

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(v_world_normal, normalize(SUN_DIR));
	v_lit = smoothstep(-0.20, 0.52, ndl);
}

void fragment() {
	vec3 p = v_local_pos;
	float m1 = sin(p.x * 4.5 + sin(p.z * 3.8)) * cos(p.y * 4.2 + sin(p.x * 3.1));
	float m2 = sin(p.z * 8.2 - p.x * 6.4) * cos(p.y * 7.5 + p.z * 5.2);
	float m3 = sin(p.x * 14.0 + p.y * 11.0 - p.z * 12.0) * 0.5 + 0.5;
	float mott = clamp(0.5 + m1 * 0.30 + m2 * 0.16 + (m3 - 0.5) * 0.10, 0.0, 1.0);

	vec3 col = mix(stone_patch, stone_mid, smoothstep(0.18, 0.56, mott));
	col = mix(col, stone_hi, smoothstep(0.52, 0.88, mott));

	float hemi = smoothstep(-0.68, 0.36, v_world_normal.y);
	col = mix(stone_base, col, hemi);

	float shade = mix(0.64, 1.04, v_lit);
	vec3 tint = mix(vec3(0.76, 0.82, 0.96), vec3(1.06, 1.02, 0.92), v_lit);
	ALBEDO = clamp(col * shade * tint, vec3(0.0), vec3(0.92));
}
