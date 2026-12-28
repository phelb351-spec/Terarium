shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.4 — CRISP FACETED HAND-PAINTED BOULDERS (Print 1 & 3!)
// - Cheap dominant-axis planar projection of user's rock_albedo (1/3 cost of triplanar!)
// - Natural velvety Print 1 moss cap (zero neon green frosting!)
// - Crisp warm-stone vs cool-indigo crevice shadow contrast!
// =========================================================================

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float rock_scale = 0.055;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.85;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(v_world_normal);
	vec2 ruv = (an.x > an.z) ? v_world_pos.zy * rock_scale : v_world_pos.xy * rock_scale;
	if (an.y > max(an.x, an.z)) {
		ruv = v_world_pos.xz * rock_scale;
	}
	vec3 rock = texture(rock_albedo, ruv).rgb * vec3(0.84, 0.86, 0.91);

	// Natural velvety Print 1 moss drape matching the meadow palette (ZERO neon!)
	float up = clamp(v_world_normal.y, 0.0, 1.0);
	vec3 moss_tex = texture(grass_albedo, v_world_pos.xz * 0.14).rgb;
	vec3 moss = mix(vec3(0.28, 0.54, 0.21), moss_tex * vec3(0.82, 0.86, 0.78), 0.55);
	float moss_mask = smoothstep(0.58, 0.76, up) * moss_amount;

	ALBEDO = clamp(mix(rock, moss, moss_mask), vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float band1 = smoothstep(-0.08, 0.14, ndl);
	float band2 = smoothstep(0.28, 0.60, ndl);
	float lit = 0.30 + band1 * 0.46 + band2 * 0.26;
	vec3 tint = mix(vec3(0.55, 0.68, 0.96), vec3(1.05, 1.00, 0.90), smoothstep(0.34, 0.86, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.78;
}
