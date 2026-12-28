shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.4 PASS 2 — EXACT PRINT 3 ("The hero. For now.") MATTE RIVER STONE
// - Warm matte painted limestone/clay beige (#C9BEB0 sunlit -> #968B80 mid -> #55515D base)
// - ZERO white egg blowout, ZERO glossy plastic sheen!
// =========================================================================

uniform vec3 stone_lit : source_color = vec3(0.66, 0.61, 0.54);
uniform vec3 stone_mid : source_color = vec3(0.49, 0.45, 0.41);
uniform vec3 stone_base : source_color = vec3(0.26, 0.25, 0.30);

varying vec3 v_local_pos;
varying vec3 v_world_normal;

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Soft painterly stone brushwork (Print 3 subtle warm/cool clay variation)
	float p1 = sin(v_local_pos.x * 4.8 + v_local_pos.y * 3.4) * cos(v_local_pos.z * 4.4 - v_local_pos.y * 2.6);
	float p2 = sin(v_local_pos.z * 8.5 + v_local_pos.x * 6.8) * 0.5 + 0.5;
	float paint = clamp(0.5 + p1 * 0.28 + (p2 - 0.5) * 0.16, 0.0, 1.0);

	vec3 col = mix(stone_mid, stone_lit, smoothstep(0.18, 0.84, paint));

	// Soft grounded ambient occlusion wrapping around the bottom sitting in grass (Print 3!)
	float hemi = smoothstep(-0.75, 0.40, v_world_normal.y);
	col = mix(stone_base, col, hemi);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	// Balanced matte lighting — rich warm top-left vs cool violet-grey bottom shadow (Print 3!)
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float soft = 0.32 + smoothstep(-0.20, 0.52, ndl) * 0.58;
	vec3 tint = mix(vec3(0.68, 0.72, 0.88), vec3(1.03, 0.99, 0.90), smoothstep(0.36, 0.88, soft));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft * tint * 0.62;
}
