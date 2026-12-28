shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// 87% Prints 1-5 (Velvety painterly Ghibli grass, golden sand, sculpted alpine cliffs)
// + ~13% Prints 21-24 (subtle crisp rock stratification & soft dithered shadow edge)

uniform vec3 grass_sunlit : source_color = vec3(0.45, 0.71, 0.22);
uniform vec3 grass_meadow : source_color = vec3(0.24, 0.59, 0.21);
uniform vec3 grass_deep : source_color = vec3(0.16, 0.45, 0.19);
uniform vec3 sand_dry : source_color = vec3(0.82, 0.73, 0.54);
uniform vec3 sand_wet : source_color = vec3(0.55, 0.47, 0.34);
uniform vec3 rock_lit : source_color = vec3(0.58, 0.61, 0.66);
uniform vec3 rock_mid : source_color = vec3(0.41, 0.45, 0.52);
uniform vec3 rock_dark : source_color = vec3(0.28, 0.33, 0.41);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;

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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	// Smooth, sweeping painterly meadow patches (EXACT Prints 1, 3, 4, 5 grass feel!)
	float macro_patch = fbm(v_world_pos.xz * 0.018);
	float brush = fbm(v_world_pos.xz * 0.14);

	vec3 grass = mix(grass_meadow, grass_sunlit, smoothstep(0.32, 0.72, macro_patch));
	grass = mix(grass_deep, grass, smoothstep(0.22, 0.65, brush * 0.55 + macro_patch * 0.45));

	// Golden shoreline beach sand & wet rim near water level
	float sand_t = clamp(v_color.r, 0.0, 1.0);
	float wet_t = clamp(v_color.b, 0.0, 1.0);
	vec3 sand = mix(sand_dry, sand_wet, wet_t) * (0.94 + brush * 0.12);

	// Sculpted alpine cliff rock on steep faces & high peaks (Prints 1, 2, 4 + 13% Print 21 strata!)
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	float rock_t = clamp(smoothstep(0.20, 0.40, slope) + v_color.g, 0.0, 1.0);

	// Organic craggy rock shading (NO zebra stripes!)
	float rock_var = fbm(vec2(v_world_pos.x * 0.06 + v_world_pos.z * 0.06, v_world_pos.y * 0.04));
	float micro_strata = vnoise(vec2(v_world_pos.x * 0.18 + v_world_pos.z * 0.18, v_world_pos.y * 0.22));
	vec3 rock = mix(rock_dark, rock_mid, smoothstep(0.25, 0.65, rock_var));
	rock = mix(rock, rock_lit, smoothstep(0.52, 0.84, rock_var * 0.7 + micro_strata * 0.3));

	vec3 col = mix(grass, sand, sand_t);
	col = mix(col, rock, rock_t);

	// Grassy moss shelves clinging to flatter mountain ledges (Print 2!)
	if (rock_t > 0.35 && v_world_normal.y > 0.74 && v_world_pos.y > 4.0 && v_world_pos.y < 75.0) {
		col = mix(col, grass_meadow, 0.65);
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
}

void light() {
	// Soft painterly Ghibli cel-lambert hybrid lighting (velvety smooth + subtle stylized contrast!)
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float soft_cel = smoothstep(-0.12, 0.25, ndl) * 0.58 + smoothstep(0.28, 0.62, ndl) * 0.34 + 0.22;
	// Cool sky-blue shadow tint + warm golden sunlit highlight
	vec3 light_tint = mix(vec3(0.68, 0.80, 1.0), vec3(1.04, 1.01, 0.92), smoothstep(0.25, 0.88, soft_cel));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft_cel * light_tint * 0.58;
}
