shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.5 PASS 2 — SOFT SCULPTED CLIFF BOULDERS (Prints 1 & 3!)
// =========================================================================

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float rock_scale = 0.042;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.72;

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
	vec3 rock_tex = texture(rock_albedo, ruv).rgb;
	vec3 rock = mix(rock_tex * vec3(0.72, 0.74, 0.79), vec3(0.46, 0.49, 0.54), 0.36);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	vec3 moss_tex = texture(grass_albedo, v_world_pos.xz * 0.12).rgb;
	vec3 moss = mix(vec3(0.28, 0.58, 0.24), moss_tex * vec3(0.76, 0.80, 0.72), 0.50);
	float moss_mask = smoothstep(0.62, 0.80, up) * moss_amount;

	ALBEDO = clamp(mix(rock, moss, moss_mask), vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float band = smoothstep(-0.14, 0.28, ndl);
	float lit = mix(0.44, 0.88, band);
	vec3 tint = mix(vec3(0.62, 0.72, 0.92), vec3(1.02, 0.99, 0.91), band);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.68;
}
