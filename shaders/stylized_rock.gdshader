shader_type spatial;
render_mode diffuse_toon, specular_disabled;

// Clean angular chiseled Ghibli cliff rocks with lush moss caps (Print 1 & 2 — zero camo cow-spots!)
uniform vec3 rock_light : source_color = vec3(0.60, 0.62, 0.66);
uniform vec3 rock_mid : source_color = vec3(0.46, 0.49, 0.54);
uniform vec3 rock_dark : source_color = vec3(0.32, 0.36, 0.42);
uniform vec3 moss_color : source_color = vec3(0.25, 0.59, 0.20);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.85;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Smooth subtle mineral tone variation — real flat 3D facets + cel shading create the chiseled look!
	float n = vnoise(vec2(v_world_pos.x * 0.16 + v_world_pos.z * 0.16, v_world_pos.y * 0.22));
	vec3 col = mix(rock_mid, rock_light, smoothstep(0.25, 0.80, n));

	// Lush grass/moss cap draped cleanly over upward faces (Print 1 waterfall rocks!)
	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float moss_edge = smoothstep(0.58, 0.74, up + (n - 0.5) * 0.12) * moss_amount;
	col = mix(col, moss_color * (0.94 + n * 0.12), moss_edge);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	// Crisp 3-step matte painterly cel shading on flat-faceted granite (Print 1!)
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float cel = 0.36;
	if (ndl > 0.42) {
		cel = 0.90;
	} else if (ndl > 0.06) {
		cel = 0.64;
	}
	vec3 tint = mix(vec3(0.72, 0.80, 0.94), vec3(1.03, 1.00, 0.94), smoothstep(0.36, 0.90, cel));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * cel * tint * 0.56;
}
