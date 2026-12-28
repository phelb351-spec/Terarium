shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.7 — VELVETY ROOT-AO GRASS + MATCHING CLOUD SHADOWS (60 FPS!)
// - Root-to-tip sunlit gradient (cool grounded base -> warm lime sunlit tip!)
// - EXACT same cloud shadow wave & meadow palette as stylized_terrain!
// - 100% OPAQUE (Early-Z ON on Adreno/Mali!)
// =========================================================================

uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_sun : source_color = vec3(0.56, 0.80, 0.25);
uniform vec3 meadow_mid : source_color = vec3(0.32, 0.68, 0.25);
uniform vec3 meadow_cool : source_color = vec3(0.18, 0.49, 0.28);
uniform vec3 fog_color : source_color = vec3(0.46, 0.74, 0.96);

uniform float wind_strength = 0.19;
uniform float fade_start = 26.0;
uniform float fade_end = 46.0;

varying vec3 v_col;
varying float v_tip;
varying float v_fog;

void vertex() {
	v_tip = clamp(UV.y, 0.0, 1.0);
	float stroke_shade = clamp(UV.x, 0.0, 1.0);

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX.y *= dist_scale;

	float wave1 = sin(TIME * 1.65 + inst_world.x * 0.09 + inst_world.z * 0.07);
	float wave2 = sin(TIME * 2.9 + inst_world.x * 0.30 - inst_world.z * 0.22) * 0.32;
	float gust = wave1 * 0.72 + wave2 * 0.28;
	float wind_band = smoothstep(0.58, 0.96, wave1 * 0.5 + 0.5) * 0.10;

	float bend = v_tip * v_tip * dist_scale;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.45 * bend;

	vec2 wash_rg = texture(macro_wash, inst_world.xz * 0.0085).rg;
	float meadow_t = smoothstep(0.16, 0.84, wash_rg.r * 0.68 + wash_rg.g * 0.32);

	// Exact same moving cloud shadows as terrain!
	vec2 c_uv = inst_world.xz * 0.0055 + vec2(TIME * 0.008, TIME * 0.004);
	float cloud_n = texture(macro_wash, c_uv).r * 0.65 + texture(macro_wash, c_uv * 2.1 + vec2(0.31, 0.17)).g * 0.35;
	float cloud_lit = smoothstep(0.18, 0.46, cloud_n);

	vec3 ground_col = mix(meadow_cool, meadow_mid, clamp(meadow_t * 1.5, 0.0, 1.0));
	ground_col = mix(ground_col, meadow_sun, clamp((meadow_t - 0.38) * 1.6, 0.0, 1.0));
	ground_col = mix(ground_col, meadow_sun * 1.06, wind_band * cloud_lit);

	// Subtle cool-shadow root -> warm sunlit lime tip + alternating brushstroke tone!
	float stroke_mult = mix(0.86, 1.12, stroke_shade);
	float root_ao = mix(0.76, 1.14, smoothstep(0.05, 0.96, v_tip));
	vec3 root_tint = mix(vec3(0.76, 0.90, 0.94), vec3(1.06, 1.02, 0.84), v_tip);

	vec3 c_tint = mix(vec3(0.68, 0.82, 0.96), vec3(1.06, 1.02, 0.90), cloud_lit);
	v_col = ground_col * stroke_mult * root_ao * root_tint * mix(0.80, 1.06, cloud_lit) * c_tint * vec3(1.05, 1.01, 0.89);
	v_fog = clamp((cam_dist - 180.0) / 290.0, 0.0, 0.74);
}

void fragment() {
	ALBEDO = mix(clamp(v_col, vec3(0.0), vec3(1.0)), fog_color, v_fog);
}
