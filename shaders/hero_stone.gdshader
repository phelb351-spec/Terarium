shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.28;

varying vec3 v_world_normal;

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
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	// Soft warm ambient grounding gradient (darker underbelly like Print 3!)
	float bottom_ao = smoothstep(-0.85, 0.45, v_world_normal.y);
	ALBEDO = tex * mix(0.58, 1.0, bottom_ao);
	ROUGHNESS = 0.92;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float bayer = bayer4x4(FRAGCOORD.xy) - 0.5;
	float d = ndl + bayer * dither_strength * 0.24;
	float lit = 0.34;
	if (d > 0.44) {
		lit = 0.92;
	} else if (d > 0.06) {
		lit = 0.64;
	}
	vec3 tint = mix(vec3(0.72, 0.78, 0.92), vec3(1.04, 0.99, 0.90), smoothstep(0.34, 0.92, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.65;
}
