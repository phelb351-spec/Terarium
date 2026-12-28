shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.6 — UNSHADED PRINT 3 MATTE RIVER STONE HERO
// =========================================================================

uniform vec3 stone_lit : source_color = vec3(0.74, 0.70, 0.64);
uniform vec3 stone_mid : source_color = vec3(0.55, 0.51, 0.47);
uniform vec3 stone_base : source_color = vec3(0.34, 0.32, 0.37);

const vec3 SUN_DIR = vec3(0.50, 0.72, 0.48);

varying vec3 v_local_pos;
varying vec3 v_world_normal;
varying float v_lit;

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(v_world_normal, normalize(SUN_DIR));
	v_lit = mix(0.62, 1.02, smoothstep(-0.20, 0.48, ndl));
}

void fragment() {
	float p1 = sin(v_local_pos.x * 4.8 + v_local_pos.y * 3.4) * cos(v_local_pos.z * 4.4 - v_local_pos.y * 2.6);
	float p2 = sin(v_local_pos.z * 8.5 + v_local_pos.x * 6.8) * 0.5 + 0.5;
	float paint = clamp(0.5 + p1 * 0.28 + (p2 - 0.5) * 0.16, 0.0, 1.0);

	vec3 col = mix(stone_mid, stone_lit, smoothstep(0.18, 0.84, paint));
	float hemi = smoothstep(-0.75, 0.42, v_world_normal.y);
	col = mix(stone_base, col, hemi);

	vec3 tint = mix(vec3(0.78, 0.82, 0.92), vec3(1.03, 1.00, 0.92), clamp((v_lit - 0.62) / 0.40, 0.0, 1.0));
	ALBEDO = clamp(col * v_lit * tint, vec3(0.0), vec3(1.0));
}
