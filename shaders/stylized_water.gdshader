shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

// ULTRA-FAST MOBILE STYLIZED WATER (Prints 1, 2, 3!)
// Pre-baked Voronoi caustics texture (2 lookups vs 9-tap nested GPU sqrt loop => 20x faster!)

uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.26, 0.76, 0.95);
uniform vec3 mid_color : source_color = vec3(0.16, 0.56, 0.90);
uniform vec3 deep_color : source_color = vec3(0.14, 0.38, 0.82);
uniform vec3 foam_color : source_color = vec3(0.96, 0.99, 1.0);
uniform vec3 caustic_color : source_color = vec3(0.68, 0.92, 1.0);
uniform float flow_speed = 0.035;
uniform vec2 flow_dir = vec2(0.0, 1.0);

varying vec3 v_world_pos;
varying vec4 v_color;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wp.x * 0.35 + TIME * 1.5) * cos(wp.z * 0.30 + TIME * 1.2) * 0.04;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_color = COLOR; // R=depth_norm, G=waterfall splash foam
}

void fragment() {
	float depth_t = clamp(v_color.r, 0.0, 1.0);
	float extra_foam = clamp(v_color.g, 0.0, 1.0);

	// Dual counter-scrolling pre-baked Voronoi caustics (silky Print 2 look at 60 FPS!)
	vec2 uv1 = v_world_pos.xz * 0.075 + flow_dir * TIME * flow_speed;
	vec2 uv2 = v_world_pos.xz * 0.052 - flow_dir.yx * TIME * flow_speed * 0.65 + vec2(0.31, 0.17);
	float c1 = texture(caustics_tex, uv1).r;
	float c2 = texture(caustics_tex, uv2).r;
	float caustic = max(c1, c2 * 0.65);

	vec3 col = mix(shallow_color, mid_color, smoothstep(0.04, 0.35, depth_t));
	col = mix(col, deep_color, smoothstep(0.32, 0.82, depth_t));
	col = mix(col, caustic_color, caustic * mix(0.42, 0.20, depth_t));

	// Crisp wavy shoreline foam + inner ripple ring (Prints 1, 2, 21-23!)
	float wob = sin(v_world_pos.x * 0.45 + v_world_pos.z * 0.38 - TIME * 2.0) * 0.022;
	float shore_foam = 1.0 - smoothstep(0.01, 0.075, depth_t + wob);
	float ripple = sin(depth_t * 34.0 - TIME * 2.5 + wob * 16.0) * 0.5 + 0.5;
	float inner_foam = smoothstep(0.80, 0.92, ripple) * (1.0 - smoothstep(0.03, 0.18, depth_t)) * 0.62;

	// Frothy waterfall plunge pool mist & foam
	float splash = smoothstep(0.16, 0.70, extra_foam + c1 * 0.18 * extra_foam);
	float total_foam = clamp(shore_foam + inner_foam + splash, 0.0, 1.0);

	col = mix(col, foam_color, total_foam);
	ALBEDO = col;
	ALPHA = clamp(mix(0.88, 0.99, total_foam), 0.0, 1.0);
}
