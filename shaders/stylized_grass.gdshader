shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.6 — UNSHADED PARALLEL WATERCOLOR BRUSHSTROKE GRASS!
// - Matches user's green checkmark drawing (dense parallel vertical rounded
//   strokes alternating bright lime-green & soft medium-green!)
// - 100% OPAQUE (Early-Z ON!), ZERO texture fetch in fragment(),
//   ZERO DirectionalLight3D, ZERO shadow map!
// =========================================================================

uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_sun : source_color = vec3(0.47, 0.74, 0.28);
uniform vec3 meadow_cool : source_color = vec3(0.24, 0.54, 0.24);
uniform vec3 fog_color : source_color = vec3(0.44, 0.72, 0.96);

uniform float wind_strength = 0.18;
uniform float fade_start = 24.0;
uniform float fade_end = 42.0;

varying vec3 v_col;
varying float v_tip;
varying float v_stroke_shade;
varying float v_fog;

void vertex() {
	v_tip = clamp(UV.y, 0.0, 1.0);
	// UV.x stores per-blade soft alternating brushstroke tone (0..1) matching user's drawing!
	v_stroke_shade = clamp(UV.x, 0.0, 1.0);

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX.y *= dist_scale;

	float wave1 = sin(TIME * 1.65 + inst_world.x * 0.085 + inst_world.z * 0.068);
	float wave2 = sin(TIME * 2.8 + inst_world.x * 0.28 - inst_world.z * 0.22) * 0.30;
	float gust = wave1 * 0.72 + wave2 * 0.28;
	float wind_band = smoothstep(0.56, 0.96, wave1 * 0.5 + 0.5) * 0.11;

	float bend = v_tip * v_tip * dist_scale;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.45 * bend;

	vec2 wash_rg = texture(macro_wash, inst_world.xz * 0.0085).rg;
	float meadow_t = smoothstep(0.18, 0.82, wash_rg.r * 0.65 + wash_rg.g * 0.35);

	vec3 ground_col = mix(meadow_cool, meadow_sun, meadow_t);
	ground_col = mix(ground_col, meadow_sun * 1.05, wind_band);

	// Soft alternating light/mid rounded vertical brushstroke shading (user's green checkmark!)
	float stroke_mult = mix(0.89, 1.11, v_stroke_shade);
	float tip_lift = mix(0.95, 1.08, smoothstep(0.10, 0.95, v_tip));
	// Exact sunlit match to terrain (terrain UP normal gives v_lit = 1.00!)
	v_col = ground_col * stroke_mult * tip_lift * vec3(1.03, 1.00, 0.92);
	v_fog = clamp((cam_dist - 180.0) / 290.0, 0.0, 0.72);
}

void fragment() {
	ALBEDO = mix(clamp(v_col, vec3(0.0), vec3(1.0)), fog_color, v_fog);
}
