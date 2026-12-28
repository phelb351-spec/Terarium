shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

uniform vec3 shallow_color : source_color = vec3(0.22, 0.70, 0.90);
uniform vec3 deep_color : source_color = vec3(0.11, 0.38, 0.78);
uniform vec3 foam_color : source_color = vec3(0.94, 0.98, 1.0);
uniform vec3 caustic_color : source_color = vec3(0.58, 0.86, 0.98);
uniform float flow_speed = 0.32;
uniform vec2 flow_dir = vec2(0.0, 1.0);
uniform float caustic_scale = 0.46;
uniform float foam_width = 0.32;
uniform float alpha_base = 0.91;

varying vec3 v_world_pos;
varying vec4 v_color;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float voronoi_edges(vec2 x, float t) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			o = 0.5 + 0.40 * sin(t + 6.2831 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	return sqrt(md2) - sqrt(md1);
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
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(wp.x * 0.55 + TIME * 1.8) * cos(wp.z * 0.50 + TIME * 1.4) * 0.035;
	VERTEX.y += wave;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_color = COLOR;
}

void fragment() {
	float depth_t = clamp(v_color.r, 0.0, 1.0);
	float extra_foam = clamp(v_color.g, 0.0, 1.0);

	// Animated Voronoi caustics (Print 2 crisp water web!)
	vec2 uv = v_world_pos.xz * caustic_scale + flow_dir * TIME * flow_speed;
	float edge = voronoi_edges(uv, TIME * 1.05);
	float caustic_line = 1.0 - smoothstep(0.015, 0.085, edge);

	// Gentle horizontal surface wave bands (Print 3!)
	float band = sin(v_world_pos.z * 1.6 + sin(v_world_pos.x * 0.45) * 1.5 - TIME * 1.6) * 0.5 + 0.5;
	float wave_shimmer = smoothstep(0.72, 0.95, band) * 0.14;

	vec3 col = mix(shallow_color, deep_color, smoothstep(0.05, 0.68, depth_t));
	col = mix(col, caustic_color, caustic_line * mix(0.42, 0.26, depth_t) + wave_shimmer);

	// Crisp wavy shoreline foam + inner ripple ring (Prints 1, 2, 21-23!)
	float wave_push = sin(v_world_pos.x * 0.85 + v_world_pos.z * 0.65 - TIME * 2.4) * 0.035;
	float shore_foam = 1.0 - smoothstep(0.015, foam_width * 0.24, depth_t + wave_push);
	float ripple_ring = sin(depth_t * 26.0 - TIME * 3.0) * 0.5 + 0.5;
	float secondary_foam = step(0.80, ripple_ring) * (1.0 - smoothstep(0.05, foam_width * 0.85, depth_t));

	// Fixed splash foam dithering (guarded against extra_foam == 0.0 bug!)
	float splash_foam = 0.0;
	if (extra_foam > 0.04) {
		float bayer = bayer4x4(FRAGCOORD.xy);
		float frothy = extra_foam * (0.75 + 0.25 * sin(TIME * 5.5 + v_world_pos.x * 2.2));
		splash_foam = step(bayer * 0.82 + 0.05, frothy);
	}

	float total_foam = clamp(shore_foam + secondary_foam * 0.62 + splash_foam, 0.0, 1.0);
	col = mix(col, foam_color, total_foam);

	ALBEDO = col;
	ALPHA = clamp(mix(alpha_base, 0.98, total_foam), 0.0, 1.0);
}
