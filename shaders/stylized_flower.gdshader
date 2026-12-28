shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.5 — 100% OPAQUE TINY PAINTED WILDFLOWERS (Prints 1, 3, 4!)
// - ZERO alpha discard / ZERO texture fetch = BLAZING fast Early-Z mobile!
// - Crisp delicate dotted meadow blossoms (Red Poppies, Golden Buttercups,
//   White Daisies, Cornflower Blue Forget-me-nots!) visible up to 78m!
// - Synchronized wind wave with terrain + grass!
// =========================================================================

uniform float wind_strength = 0.20;
uniform float fade_start = 48.0;
uniform float fade_end = 78.0;

varying vec3 v_col;
varying vec3 v_up_view;

void vertex() {
	float tip = clamp(UV.y, 0.0, 1.0);
	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX *= dist_scale;

	float wave = sin(TIME * 1.65 + inst_world.x * 0.085 + inst_world.z * 0.068);
	float bend = tip * tip * dist_scale;
	VERTEX.x += wave * wind_strength * bend;
	VERTEX.z += wave * wind_strength * 0.52 * bend;

	// Petal vertex color blended smoothly with species color in COLOR.rgb
	// Center dot (UV.x < 0.5) stays darker warm gold / dark poppy eye
	vec3 base_petal = INSTANCE_CUSTOM.rgb;
	vec3 stem_col = vec3(0.28, 0.66, 0.24);
	vec3 head_col = mix(base_petal, vec3(0.18, 0.12, 0.10), step(0.85, INSTANCE_CUSTOM.a) * (1.0 - UV.x));
	head_col = mix(head_col, vec3(0.98, 0.80, 0.16), step(0.25, INSTANCE_CUSTOM.a) * (1.0 - step(0.75, INSTANCE_CUSTOM.a)) * (1.0 - UV.x));
	v_col = mix(stem_col, head_col, smoothstep(0.32, 0.55, tip));
	v_up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	NORMAL = v_up_view;
	ALBEDO = clamp(v_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float lit = mix(0.76, 1.04, smoothstep(-0.15, 0.35, ndl));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * 0.82;
}
