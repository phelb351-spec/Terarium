shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// PRO TRIPLANAR HAND-PAINTED BOULDER SHADER (Monumental scale - zero tiny repeating bricks!)
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float rock_scale = 0.048;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.88;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = abs(v_world_normal);
	w = pow(w, vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 cx = texture(rock_albedo, v_world_pos.zy * rock_scale).rgb;
	vec3 cy = texture(rock_albedo, v_world_pos.xz * rock_scale).rgb;
	vec3 cz = texture(rock_albedo, v_world_pos.xy * rock_scale).rgb;
	vec3 rock = (cx * w.x + cy * w.y + cz * w.z) * vec3(0.74, 0.76, 0.82);

	// Rich natural hand-painted moss cap draped over boulder tops (Print 1!)
	float up = clamp(v_world_normal.y, 0.0, 1.0);
	vec3 moss = texture(grass_albedo, v_world_pos.xz * 0.14).rgb * vec3(0.76, 0.90, 0.68);
	float moss_mask = smoothstep(0.56, 0.74, up) * moss_amount;

	ALBEDO = clamp(mix(rock, moss, moss_mask), vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float cel = smoothstep(-0.12, 0.26, ndl) * 0.56 + smoothstep(0.30, 0.65, ndl) * 0.30 + 0.26;
	vec3 tint = mix(vec3(0.72, 0.80, 0.95), vec3(1.03, 1.00, 0.93), smoothstep(0.28, 0.88, cel));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * cel * tint * 0.52;
}
