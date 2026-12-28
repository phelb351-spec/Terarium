shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// EXACT Print 3 ("The hero. For now.") matte velvety painted river stone!
// Warm matte beige-taupe stone (NO shiny pearl blowout, NO ugly black dots!)
uniform vec3 stone_lit : source_color = vec3(0.74, 0.69, 0.62);
uniform vec3 stone_mid : source_color = vec3(0.56, 0.51, 0.46);
uniform vec3 stone_dark : source_color = vec3(0.34, 0.32, 0.35);

varying vec3 v_local_pos;
varying vec3 v_world_normal;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0, 0, 0));
	float n100 = hash31(i + vec3(1, 0, 0));
	float n010 = hash31(i + vec3(0, 1, 0));
	float n110 = hash31(i + vec3(1, 1, 0));
	float n001 = hash31(i + vec3(0, 0, 1));
	float n101 = hash31(i + vec3(1, 0, 1));
	float n011 = hash31(i + vec3(0, 1, 1));
	float n111 = hash31(i + vec3(1, 1, 1));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Soft organic painterly stone brushwork in object space
	float m1 = noise3(v_local_pos * 3.8 + vec3(1.4, 2.7, 0.9));
	float m2 = noise3(v_local_pos * 8.5 + vec3(5.1, 1.3, 4.2));
	float paint = m1 * 0.65 + m2 * 0.35;

	vec3 col = mix(stone_mid, stone_lit, smoothstep(0.24, 0.76, paint));

	// Soft grounded ambient occlusion on lower half (Print 3!)
	float hemi = smoothstep(-0.72, 0.45, v_world_normal.y);
	col = mix(stone_dark * 0.86, col, hemi);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.98;
}

void light() {
	// Balanced matte lighting — never blows out to white!
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float soft = smoothstep(-0.22, 0.55, ndl) * 0.58 + 0.34;
	vec3 tint = mix(vec3(0.76, 0.80, 0.92), vec3(1.02, 0.99, 0.92), smoothstep(0.35, 0.90, soft));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft * tint * 0.46;
}
