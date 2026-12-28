shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Seamless BotW / Print 3 & 4 grass blades:
// Root color matches the exact terrain grass fBm beneath so blades melt organically into the hill!

uniform vec3 grass_sunlit : source_color = vec3(0.47, 0.73, 0.23);
uniform vec3 grass_meadow : source_color = vec3(0.25, 0.60, 0.21);
uniform vec3 grass_deep : source_color = vec3(0.17, 0.47, 0.19);
uniform float wind_strength = 0.14;

varying vec3 v_world_pos;
varying float v_tip;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.13 + vec2(5.2, 1.3));
	v += 0.15 * vnoise(p * 4.41 + vec2(9.1, 6.7));
	return v;
}

void vertex() {
	v_tip = clamp(UV.y, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Sweeping rolling wind gusts across the meadow (Prints 3 & 4!)
	float gust = sin(TIME * 2.2 + wp.x * 0.22 + wp.z * 0.16) * 0.65 + sin(TIME * 3.8 + wp.x * 0.55) * 0.35;
	VERTEX.x += gust * wind_strength * v_tip * v_tip;
	VERTEX.z += gust * wind_strength * 0.55 * v_tip * v_tip;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Point normals gently upward so blades blend seamlessly with meadow shading!
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.72));
}

void fragment() {
	float macro_patch = fbm(v_world_pos.xz * 0.018);
	float brush = fbm(v_world_pos.xz * 0.14);
	vec3 ground_col = mix(grass_meadow, grass_sunlit, smoothstep(0.32, 0.72, macro_patch));
	ground_col = mix(grass_deep, ground_col, smoothstep(0.22, 0.65, brush * 0.55 + macro_patch * 0.45));

	// Slight sunlit lift at blade tips
	vec3 tip_col = ground_col * vec3(1.12, 1.14, 0.96);
	ALBEDO = clamp(mix(ground_col * 0.96, tip_col, v_tip), vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.95;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float soft_cel = smoothstep(-0.12, 0.25, ndl) * 0.58 + smoothstep(0.28, 0.62, ndl) * 0.34 + 0.22;
	vec3 light_tint = mix(vec3(0.68, 0.80, 1.0), vec3(1.04, 1.01, 0.92), smoothstep(0.25, 0.88, soft_cel));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft_cel * light_tint * 0.58;
}
