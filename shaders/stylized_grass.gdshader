shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.4 PASS 2 — SILKY VELVETY WATERCOLOR 3D GRASS (Prints 1, 3, 4!)
// - Ultra-harmonious low-contrast painterly blend with terrain beneath
// - Sweeping sunlit Ghibli wind waves across the entire continuous carpet!
// =========================================================================

uniform sampler2D grass_card : filter_linear_mipmap, repeat_disable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_cool_tint : source_color = vec3(0.68, 0.82, 0.72);
uniform vec3 meadow_warm_tint : source_color = vec3(1.06, 1.02, 0.74);
uniform vec3 base_meadow_rgb : source_color = vec3(0.28, 0.53, 0.21);
uniform vec3 tip_sun_boost : source_color = vec3(0.44, 0.67, 0.24);

uniform float wind_strength = 0.22;
uniform float fade_start = 24.0;
uniform float fade_end = 37.0;

varying vec3 v_base_col;
varying vec3 v_tip_col;
varying float v_tip;
varying float v_gust;

void vertex() {
	v_tip = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX.y *= dist_scale;

	float wave1 = sin(TIME * 2.0 + inst_world.x * 0.14 + inst_world.z * 0.11);
	float wave2 = sin(TIME * 3.4 + inst_world.x * 0.34 - inst_world.z * 0.26) * 0.45;
	float gust = wave1 * 0.68 + wave2 * 0.32;
	v_gust = gust * 0.5 + 0.5;

	float bend = v_tip * v_tip * dist_scale;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.55 * bend;

	vec2 wash_rg = texture(macro_wash, inst_world.xz * 0.0095).rg;
	float meadow_t = smoothstep(0.20, 0.80, wash_rg.r * 0.68 + wash_rg.g * 0.32);

	v_base_col = base_meadow_rgb * mix(meadow_cool_tint, meadow_warm_tint, meadow_t);
	v_tip_col = mix(v_base_col * 1.12, tip_sun_boost, 0.30 + v_gust * 0.22);

	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 card = texture(grass_card, UV);
	ALPHA = card.a;
	ALPHA_SCISSOR_THRESHOLD = 0.44;

	// Soft velvety watercolor brush tone (narrower luminance variance so field melts like Print 3 & 4!)
	float blade_var = mix(1.0, 0.94 + card.r * 0.10, v_tip);
	vec3 col = mix(v_base_col, v_tip_col, smoothstep(0.15, 0.96, v_tip)) * blade_var;
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.98;
}

void light() {
	// IDENTICAL cel-lighting curve to stylized_terrain.gdshader => 100% seamless ground melt!
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float band1 = smoothstep(-0.06, 0.16, ndl);
	float band2 = smoothstep(0.32, 0.64, ndl);
	float lit = 0.30 + band1 * 0.46 + band2 * 0.24;
	vec3 tint = mix(vec3(0.52, 0.67, 0.96), vec3(1.04, 0.99, 0.89), smoothstep(0.34, 0.86, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.66;
}
