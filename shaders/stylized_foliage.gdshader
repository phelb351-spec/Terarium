shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Painterly Ghibli tree & flower foliage shader (Prints 1-5!)
uniform vec3 shadow_tint : source_color = vec3(0.56, 0.72, 0.88);
uniform vec3 sun_tint : source_color = vec3(1.06, 1.02, 0.88);
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.8;
uniform float darken_bottom = 0.35;

varying vec3 v_col;
varying float v_height_t;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_height_t = clamp(UV.y, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wp.x * 0.18 + wp.z * 0.14) * wind_strength * v_height_t;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.6;
	v_col = COLOR.rgb;
}

void fragment() {
	// Subtle ambient occlusion toward inner/lower canopy (Print 1 & 5 depth!)
	float ao = mix(1.0 - darken_bottom, 1.08, v_height_t);
	ALBEDO = clamp(v_col * ao, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
}

void light() {
	// Soft wrapped painterly cel lighting so tree crowns look fluffy and lush!
	float ndl = (dot(NORMAL, LIGHT) * 0.68 + 0.32) * ATTENUATION;
	float cel = smoothstep(0.05, 0.45, ndl) * 0.62 + smoothstep(0.45, 0.82, ndl) * 0.28 + 0.24;
	vec3 tint = mix(shadow_tint, sun_tint, smoothstep(0.28, 0.90, cel));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * cel * tint * 0.56;
}
