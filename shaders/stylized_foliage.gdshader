shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.5 PASS 2 — RICH STUDIO GHIBLI FOREST FOLIAGE (Prints 1-5!)
// - Deep forest contrast against sunlit meadow + fixed backface lighting!
// =========================================================================

uniform vec3 shadow_tint : source_color = vec3(0.46, 0.64, 0.82);
uniform vec3 sun_tint : source_color = vec3(1.04, 1.00, 0.82);
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.5;
uniform float darken_bottom = 0.24;

varying vec3 v_col;
varying float v_height_t;
varying vec3 v_world_normal;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_height_t = clamp(UV.y, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wp.x * 0.14 + wp.z * 0.11) * wind_strength * v_height_t;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.55;
	v_col = COLOR.rgb;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = FRONT_FACING ? v_world_normal : normalize(vec3(v_world_normal.x * 0.4, max(0.35, -v_world_normal.y), v_world_normal.z * 0.4));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float ao = mix(1.0 - darken_bottom, 1.06, v_height_t);
	ALBEDO = clamp(v_col * ao, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = (dot(NORMAL, LIGHT) * 0.68 + 0.32) * ATTENUATION;
	float band = smoothstep(0.06, 0.44, ndl);
	float hi = smoothstep(0.56, 0.88, ndl);
	float lit = mix(0.40, 0.84, band) + hi * 0.12;
	vec3 tint = mix(shadow_tint, sun_tint, band);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.68;
}
