shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform vec3 rock_light : source_color = vec3(0.52, 0.53, 0.56);
uniform vec3 rock_mid : source_color = vec3(0.36, 0.38, 0.42);
uniform vec3 rock_dark : source_color = vec3(0.22, 0.25, 0.30);
uniform vec3 moss_color : source_color = vec3(0.21, 0.52, 0.16);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.72;
uniform float strata_strength : hint_range(0.0, 1.0) = 0.35;
uniform float height_grad_scale = 0.0;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.24;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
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
}

void fragment() {
	vec2 p_uv = floor(vec2(v_world_pos.x + v_world_pos.z, v_world_pos.y) * 5.0);
	float grain = (hash21(p_uv) - 0.5) * 0.035;

	vec3 col = mix(rock_mid, rock_light, 0.45);
	if (strata_strength > 0.01) {
		float strata = sin(v_world_pos.y * 0.9 + v_world_pos.x * 0.25) * 0.5 + 0.5;
		col = mix(rock_mid, rock_light, smoothstep(0.3, 0.75, strata) * strata_strength + 0.25);
	}
	if (height_grad_scale > 0.001) {
		// Smooth alpine atmospheric height gradient for giant distant peaks (no zebra stripes!)
		float ht = clamp(v_world_pos.y * height_grad_scale, 0.0, 1.0);
		col = mix(rock_dark, rock_light, smoothstep(0.08, 0.88, ht));
	}
	col += grain;

	// Lush green moss cap on upward-facing boulder tops (Print 1!)
	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float moss_mask = smoothstep(0.56, 0.76, up) * moss_amount;
	col = mix(col, moss_color + grain * 0.4, moss_mask);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.92;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float bayer = bayer4x4(FRAGCOORD.xy) - 0.5;
	float d = ndl + bayer * dither_strength * 0.22;
	float lit = 0.36;
	if (d > 0.42) {
		lit = 0.92;
	} else if (d > 0.05) {
		lit = 0.65;
	}
	vec3 tint = mix(vec3(0.72, 0.82, 1.0), vec3(1.02, 0.99, 0.93), smoothstep(0.36, 0.92, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.66;
}
