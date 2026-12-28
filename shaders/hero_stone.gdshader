shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.5 PASS 2 — PRINT 3 ("The hero. For now.") MATTE RIVER STONE
// - Balanced warm matte limestone beige (zero white egg blowout!)
// =========================================================================

uniform vec3 stone_lit : source_color = vec3(0.68, 0.64, 0.58);
uniform vec3 stone_mid : source_color = vec3(0.51, 0.48, 0.44);
uniform vec3 stone_base : source_color = vec3(0.30, 0.28, 0.33);

varying vec3 v_local_pos;
varying vec3 v_world_normal;

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float p1 = sin(v_local_pos.x * 4.8 + v_local_pos.y * 3.4) * cos(v_local_pos.z * 4.4 - v_local_pos.y * 2.6);
	float p2 = sin(v_local_pos.z * 8.5 + v_local_pos.x * 6.8) * 0.5 + 0.5;
	float paint = clamp(0.5 + p1 * 0.28 + (p2 - 0.5) * 0.16, 0.0, 1.0);

	vec3 col = mix(stone_mid, stone_lit, smoothstep(0.18, 0.84, paint));
	float hemi = smoothstep(-0.75, 0.42, v_world_normal.y);
	col = mix(stone_base, col, hemi);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float soft = mix(0.46, 0.84, smoothstep(-0.18, 0.48, ndl));
	vec3 tint = mix(vec3(0.68, 0.72, 0.88), vec3(1.02, 0.99, 0.91), smoothstep(0.5, 0.9, soft));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft * tint * 0.64;
}
