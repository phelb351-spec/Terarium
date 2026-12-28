shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.4 — RICH STUDIO GHIBLI TREE & REED FOLIAGE SHADER (Prints 1-5!)
// - Deep grounded forest teal-blue shadows vs warm sunlit olive-green crowns!
// =========================================================================

uniform vec3 shadow_tint : source_color = vec3(0.46, 0.64, 0.88);
uniform vec3 sun_tint : source_color = vec3(1.08, 1.02, 0.84);
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.7;
uniform float darken_bottom = 0.34;

varying vec3 v_col;
varying float v_height_t;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_height_t = clamp(UV.y, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wp.x * 0.16 + wp.z * 0.13) * wind_strength * v_height_t;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.6;
	v_col = COLOR.rgb;
}

void fragment() {
	float ao = mix(1.0 - darken_bottom, 1.06, v_height_t);
	ALBEDO = clamp(v_col * ao, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
}

void light() {
	float ndl = (dot(NORMAL, LIGHT) * 0.72 + 0.28) * ATTENUATION;
	float band1 = smoothstep(0.08, 0.36, ndl);
	float band2 = smoothstep(0.48, 0.78, ndl);
	float lit = 0.28 + band1 * 0.48 + band2 * 0.26;
	vec3 tint = mix(shadow_tint, sun_tint, smoothstep(0.32, 0.88, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.80;
}
