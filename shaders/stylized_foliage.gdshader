shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

uniform vec3 base_color : source_color = vec3(0.18, 0.48, 0.17);
uniform vec3 tip_color : source_color = vec3(0.36, 0.68, 0.20);
uniform float wind_strength = 0.14;
uniform float wind_speed = 2.0;
uniform float use_instance_color = 0.0;
uniform float dither_strength = 0.25;

varying vec3 v_col;
varying float v_height_t;

float bayer4x4(vec2 frag_coord) {
	int x = int(mod(floor(frag_coord.x), 4.0));
	int y = int(mod(floor(frag_coord.y), 4.0));
	int idx = y * 4 + x;
	const float m[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx];
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// UV.y stores normalized vertical position (0=root, 1=tip)
	v_height_t = clamp(UV.y, 0.0, 1.0);
	float sway = sin(TIME * wind_speed + wp.x * 0.45 + wp.z * 0.35) * wind_strength * v_height_t;
	VERTEX.x += sway;
	VERTEX.z += sway * 0.65;

	if (use_instance_color > 0.5) {
		v_col = COLOR.rgb;
	} else {
		v_col = mix(base_color, tip_color, v_height_t);
	}
}

void fragment() {
	ALBEDO = clamp(v_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.9;
}

void light() {
	// Soft stylized foliage lighting (slightly wrapped so leaves stay lush and readable)
	float ndl = (dot(NORMAL, LIGHT) * 0.72 + 0.28) * ATTENUATION;
	float bayer = bayer4x4(FRAGCOORD.xy) - 0.5;
	float d = ndl + bayer * dither_strength * 0.20;
	float lit = 0.42;
	if (d > 0.42) {
		lit = 0.94;
	} else if (d > 0.14) {
		lit = 0.68;
	}
	vec3 tint = mix(vec3(0.76, 0.88, 1.0), vec3(1.04, 1.01, 0.90), smoothstep(0.42, 0.94, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.68;
}
