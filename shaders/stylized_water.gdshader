shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

// =========================================================================
// TERARIUM v0.4 — VIBRANT PRINT 1 & PRINT 2 COBALT-CERULEAN WATER (60 FPS!)
// - Deep rich Print 2 cobalt blue + luminous turquoise shallows
// - Crisp delicate pre-baked Voronoi web caustics (2 cheap texture lookups!)
// - Clean wavy white shoreline foam ribbon + gentle inner ripple!
// =========================================================================

uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.28, 0.78, 0.96);
uniform vec3 mid_color : source_color = vec3(0.16, 0.54, 0.90);
uniform vec3 deep_color : source_color = vec3(0.11, 0.36, 0.82);
uniform vec3 foam_color : source_color = vec3(0.97, 0.99, 1.0);
uniform vec3 caustic_color : source_color = vec3(0.76, 0.94, 1.0);
uniform float flow_speed = 0.032;
uniform vec2 flow_dir = vec2(0.0, 1.0);

varying vec3 v_world_pos;
varying vec4 v_color;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wp.x * 0.35 + TIME * 1.5) * cos(wp.z * 0.30 + TIME * 1.2) * 0.035;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_color = COLOR;
}

void fragment() {
	float depth_t = clamp(v_color.r, 0.0, 1.0);
	float extra_foam = clamp(v_color.g, 0.0, 1.0);

	// Dual counter-scrolling delicate Voronoi web (Print 2 signature look!)
	vec2 uv1 = v_world_pos.xz * 0.088 + flow_dir * TIME * flow_speed;
	vec2 uv2 = v_world_pos.xz * 0.064 - flow_dir.yx * TIME * flow_speed * 0.65 + vec2(0.31, 0.17);
	float c1 = texture(caustics_tex, uv1).r;
	float c2 = texture(caustics_tex, uv2).r;
	float caustic = max(c1, c2 * 0.58);

	vec3 col = mix(shallow_color, mid_color, smoothstep(0.04, 0.36, depth_t));
	col = mix(col, deep_color, smoothstep(0.30, 0.85, depth_t));
	col = mix(col, caustic_color, caustic * mix(0.46, 0.24, depth_t));

	// Crisp wavy shoreline foam ribbon + gentle inner shore ripple
	float wob = sin(v_world_pos.x * 0.45 + v_world_pos.z * 0.38 - TIME * 2.1) * 0.020;
	float shore_foam = 1.0 - smoothstep(0.015, 0.070, depth_t + wob);
	float ripple = sin(depth_t * 32.0 - TIME * 2.4 + wob * 14.0) * 0.5 + 0.5;
	float inner_foam = smoothstep(0.84, 0.94, ripple) * (1.0 - smoothstep(0.04, 0.16, depth_t)) * 0.52;

	// Frothy circular waterfall plunge foam
	float splash = smoothstep(0.22, 0.78, extra_foam + c1 * 0.22 * extra_foam);
	float total_foam = clamp(shore_foam + inner_foam + splash, 0.0, 1.0);

	col = mix(col, foam_color, total_foam);
	ALBEDO = col;
	ALPHA = clamp(mix(0.90, 0.99, total_foam), 0.0, 1.0);
}
