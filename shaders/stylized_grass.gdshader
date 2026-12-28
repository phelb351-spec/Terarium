shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.8 — FULL-AREA LOW-POLY GRASS (NO GLOW + MATCHING SHADE!)
// - Exact 1:1 matte color match to stylized_terrain.gdshader
// - Short everywhere, taller lush tufts in organic noise patches (via scale!)
// - ZERO ALPHA_SCISSOR / Early-Z 100% ON!
// =========================================================================

uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_sun : source_color = vec3(0.45, 0.69, 0.25);
uniform vec3 meadow_mid : source_color = vec3(0.28, 0.59, 0.24);
uniform vec3 meadow_cool : source_color = vec3(0.18, 0.45, 0.26);
uniform vec3 fog_color : source_color = vec3(0.46, 0.74, 0.96);

uniform float wind_strength = 0.17;
uniform float fade_start = 32.0;
uniform float fade_end = 56.0;

varying vec3 v_col;
varying float v_fog;

void vertex() {
	float tip = clamp(UV.y, 0.0, 1.0);
	float stroke_shade = clamp(UV.x, 0.0, 1.0);

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX.y *= dist_scale;

	float wave1 = sin(TIME * 1.55 + inst_world.x * 0.085 + inst_world.z * 0.068);
	float wave2 = sin(TIME * 2.7 + inst_world.x * 0.28 - inst_world.z * 0.22) * 0.28;
	float gust = wave1 * 0.72 + wave2 * 0.28;
	float wind_band = smoothstep(0.60, 0.96, wave1 * 0.5 + 0.5) * 0.08;

	float bend = tip * tip * dist_scale;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.45 * bend;

	vec2 wash_rg = texture(macro_wash, inst_world.xz * 0.0085).rg;
	float meadow_t = smoothstep(0.16, 0.84, wash_rg.r * 0.68 + wash_rg.g * 0.32);

	vec2 c_uv = inst_world.xz * 0.0050 + vec2(TIME * 0.007, TIME * 0.0035);
	float cloud_lit = smoothstep(0.12, 0.40, texture(macro_wash, c_uv).r);

	vec3 ground_col = mix(meadow_cool, meadow_mid, clamp(meadow_t * 1.5, 0.0, 1.0));
	ground_col = mix(ground_col, meadow_sun, clamp((meadow_t - 0.38) * 1.6, 0.0, 1.0));
	ground_col = mix(ground_col, meadow_sun, wind_band * cloud_lit);

	// Soft matte brushstroke shade + gentle root AO (capped, ZERO glow!)
	float stroke_mult = mix(0.90, 1.04, stroke_shade);
	float root_ao = mix(0.86, 1.02, smoothstep(0.05, 0.95, tip));
	vec3 c_tint = mix(vec3(0.84, 0.91, 0.98), vec3(1.00, 0.98, 0.92), cloud_lit);
	v_col = ground_col * stroke_mult * root_ao * mix(0.89, 1.00, cloud_lit) * c_tint;
	v_fog = clamp((cam_dist - 180.0) / 290.0, 0.0, 0.74);
}

void fragment() {
	ALBEDO = mix(clamp(v_col, vec3(0.0), vec3(0.92)), fog_color, v_fog);
}
