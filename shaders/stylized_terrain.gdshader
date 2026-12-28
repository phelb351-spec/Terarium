shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform vec3 grass_bright : source_color = vec3(0.32, 0.62, 0.16);
uniform vec3 grass_mid : source_color = vec3(0.18, 0.48, 0.15);
uniform vec3 grass_deep : source_color = vec3(0.11, 0.34, 0.13);
uniform vec3 sand_color : source_color = vec3(0.76, 0.66, 0.46);
uniform vec3 wet_sand_color : source_color = vec3(0.46, 0.39, 0.28);
uniform vec3 cliff_light : source_color = vec3(0.46, 0.48, 0.52);
uniform vec3 cliff_dark : source_color = vec3(0.26, 0.29, 0.34);
uniform float dither_strength : hint_range(0.0, 1.0) = 0.22;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	// Painterly Ghibli macro sunlit meadow patches (Prints 1, 3, 5)
	float macro_n = value_noise(v_world_pos.xz * 0.045);
	float mid_n = value_noise(v_world_pos.xz * 0.14 + vec2(11.3, 4.7));

	// Fine subtle retro-3D texel grain (crisp without giant checkerboards!)
	vec2 pixel_uv = floor(v_world_pos.xz * 9.0);
	float grain = (hash21(pixel_uv) - 0.5) * 0.032;

	float patch_t = smoothstep(0.28, 0.76, macro_n * 0.65 + mid_n * 0.35);
	vec3 grass = mix(grass_mid, grass_bright, patch_t);
	grass = mix(grass_deep, grass, smoothstep(0.16, 0.58, mid_n + v_color.a * 0.28));
	grass += vec3(grain * 0.5, grain, grain * 0.3);

	// Slope-based rocky cliffs (stratified look blending Prints 1, 2, 21)
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	float rock_mask = clamp(smoothstep(0.24, 0.45, slope) + v_color.g, 0.0, 1.0);
	float rock_band = value_noise(vec2(v_world_pos.x * 0.18 + v_world_pos.z * 0.18, v_world_pos.y * 0.48));
	float strata = floor(rock_band * 3.5) / 3.5;
	vec3 rock = mix(cliff_dark, cliff_light, strata) + grain * 0.6;

	// Golden beach sand + damp dark shoreline
	float sand_mask = clamp(v_color.r, 0.0, 1.0);
	float wet_mask = clamp(v_color.b, 0.0, 1.0);
	vec3 sand = mix(sand_color, wet_sand_color, wet_mask) + grain * 0.4;

	vec3 col = mix(grass, sand, sand_mask);
	col = mix(col, rock, rock_mask);

	// Mossy ledges on upward rock surfaces
	if (rock_mask > 0.3 && v_world_normal.y > 0.68 && v_world_pos.y > 1.0) {
		col = mix(col, grass_mid, 0.60);
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
}

void light() {
	// Balanced stylized cel lighting with subtle Bayer 4x4 dither transition
	float ndl = dot(NORMAL, LIGHT);
	float atten_ndl = ndl * ATTENUATION;
	float bayer = bayer4x4(FRAGCOORD.xy) - 0.5;
	float dithered = atten_ndl + bayer * dither_strength * 0.24;

	float lit = 0.36;
	if (dithered > 0.38) {
		lit = 0.92;
	} else if (dithered > 0.04) {
		lit = 0.66;
	}

	vec3 shadow_tint = mix(vec3(0.74, 0.85, 1.02), vec3(1.03, 1.0, 0.92), smoothstep(0.36, 0.92, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * shadow_tint * 0.68;
}
