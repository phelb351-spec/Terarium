shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

// Luminous stylized water matching Prints 1, 2, 3 + 13% crisp foam from Prints 21-23!
// Fine shimmering caustics (NO clunky giant hexagons!), silky azure-cobalt depth,
// and organic animated white shoreline foam!

uniform vec3 shallow_color : source_color = vec3(0.26, 0.76, 0.95);
uniform vec3 mid_color : source_color = vec3(0.16, 0.56, 0.90);
uniform vec3 deep_color : source_color = vec3(0.14, 0.38, 0.82);
uniform vec3 foam_color : source_color = vec3(0.96, 0.99, 1.0);
uniform vec3 caustic_color : source_color = vec3(0.64, 0.90, 1.0);
uniform float flow_speed = 0.35;
uniform vec2 flow_dir = vec2(0.0, 1.0);

varying vec3 v_world_pos;
varying vec4 v_color;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float voronoi_fine(vec2 x, float t) {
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

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(wp.x * 0.35 + TIME * 1.6) * cos(wp.z * 0.30 + TIME * 1.3) * 0.05;
	VERTEX.y += wave;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_color = COLOR; // R = depth_norm (0=shore, 1=deep), G = splash foam
}

void fragment() {
	float depth_t = clamp(v_color.r, 0.0, 1.0);
	float extra_foam = clamp(v_color.g, 0.0, 1.0);

	// Distance fade for caustics so far water looks silky smooth like Print 2!
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float caustic_fade = 1.0 - smoothstep(45.0, 175.0, cam_dist);

	// Fine delicate Voronoi caustics web (Print 2 scale!)
	vec2 uv = v_world_pos.xz * 0.48 + flow_dir * TIME * flow_speed;
	float edge = voronoi_fine(uv, TIME * 1.05);
	float caustic = (1.0 - smoothstep(0.012, 0.065, edge)) * caustic_fade;

	// Subtle sunlit sparkle shimmer (clean, zero oval polka-dashes!)
	float w_shimmer = sin(v_world_pos.z * 0.35 + v_world_pos.x * 0.12 - TIME * 1.2) * 0.5 + 0.5;
	float gentle_glint = smoothstep(0.65, 0.98, w_shimmer) * 0.07;

	// 3-stop luminous water color
	vec3 col = mix(shallow_color, mid_color, smoothstep(0.04, 0.35, depth_t));
	col = mix(col, deep_color, smoothstep(0.32, 0.82, depth_t));

	col = mix(col, caustic_color, caustic * mix(0.38, 0.22, depth_t) + gentle_glint);

	// Crisp organic shoreline foam + gentle secondary ripple band (Prints 1, 2, 21-23!)
	float shore_wob = sin(v_world_pos.x * 0.45 + v_world_pos.z * 0.38 - TIME * 2.1) * 0.025;
	float shore_foam = 1.0 - smoothstep(0.01, 0.075, depth_t + shore_wob);
	float ripple_wave = sin(depth_t * 36.0 - TIME * 2.6 + shore_wob * 18.0) * 0.5 + 0.5;
	float inner_foam = smoothstep(0.78, 0.90, ripple_wave) * (1.0 - smoothstep(0.03, 0.20, depth_t)) * 0.65;

	// Frothy waterfall plunge pool mist & foam ring (Print 1!)
	float splash = smoothstep(0.18, 0.72, extra_foam + sin(v_world_pos.x * 1.4 + TIME * 4.0) * 0.08 * extra_foam);

	float total_foam = clamp(shore_foam + inner_foam + splash, 0.0, 1.0);
	col = mix(col, foam_color, total_foam);

	// Subtle distant sky reflection tint
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	col = mix(col, vec3(0.66, 0.86, 1.0), fresnel * 0.22);

	ALBEDO = col;
	ALPHA = clamp(mix(0.88, 0.99, total_foam), 0.0, 1.0);
}
