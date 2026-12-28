shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.5 PASS 2 — 100% OPAQUE SILKY GHIBLI GRASS (NO NEON / NO DARK!)
// - Exact 1:1 color & lighting match to stylized_terrain.gdshader!
// - Zero ALPHA_SCISSOR / Zero discard => Full Early-Z speed on mobile!
// =========================================================================

uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_sun : source_color = vec3(0.45, 0.71, 0.27);
uniform vec3 meadow_cool : source_color = vec3(0.22, 0.52, 0.24);
uniform vec3 tip_warm : source_color = vec3(0.50, 0.76, 0.29);

uniform float wind_strength = 0.20;
uniform float fade_start = 24.0;
uniform float fade_end = 44.0;

varying vec3 v_base_col;
varying vec3 v_tip_col;
varying float v_tip;
varying vec3 v_up_view;

void vertex() {
	v_tip = clamp(UV.y, 0.0, 1.0);
	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX.y *= dist_scale;
	VERTEX.x *= mix(0.65, 1.0, dist_scale);
	VERTEX.z *= mix(0.65, 1.0, dist_scale);

	float wave1 = sin(TIME * 1.65 + inst_world.x * 0.085 + inst_world.z * 0.068);
	float wave2 = sin(TIME * 3.0 + inst_world.x * 0.32 - inst_world.z * 0.24) * 0.35;
	float gust = wave1 * 0.72 + wave2 * 0.28;
	float wind_band = smoothstep(0.56, 0.96, wave1 * 0.5 + 0.5) * 0.12;

	float bend = v_tip * v_tip * dist_scale;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.52 * bend;

	vec2 wash_rg = texture(macro_wash, inst_world.xz * 0.0085).rg;
	float meadow_t = smoothstep(0.18, 0.82, wash_rg.r * 0.65 + wash_rg.g * 0.35);

	vec3 ground_col = mix(meadow_cool, meadow_sun, meadow_t);
	ground_col = mix(ground_col, meadow_sun * 1.04, wind_band);

	v_base_col = ground_col * 0.92;
	v_tip_col = mix(ground_col * 1.05, tip_warm, 0.26 + wind_band * 0.6);
	v_up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	NORMAL = v_up_view;
	ALBEDO = clamp(mix(v_base_col, v_tip_col, smoothstep(0.08, 0.96, v_tip)), vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float band = smoothstep(-0.14, 0.28, ndl);
	float hi = smoothstep(0.38, 0.78, ndl);
	float lit = mix(0.46, 0.84, band) + hi * 0.12;
	vec3 tint = mix(vec3(0.62, 0.74, 0.94), vec3(1.03, 0.99, 0.90), band);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.68;
}
