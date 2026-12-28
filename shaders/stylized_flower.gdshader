shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.6 — ULTRA-FAST UNSHADED WILDFLOWERS (Prints 1, 3, 4!)
// =========================================================================

uniform float wind_strength = 0.18;
uniform float fade_start = 48.0;
uniform float fade_end = 78.0;

varying vec3 v_col;

void vertex() {
	float tip = clamp(UV.y, 0.0, 1.0);
	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX *= dist_scale;

	float wave = sin(TIME * 1.65 + inst_world.x * 0.085 + inst_world.z * 0.068);
	float bend = tip * tip * dist_scale;
	VERTEX.x += wave * wind_strength * bend;
	VERTEX.z += wave * wind_strength * 0.45 * bend;

	vec3 base_petal = INSTANCE_CUSTOM.rgb;
	vec3 stem_col = vec3(0.28, 0.62, 0.24);
	vec3 head_col = mix(base_petal, vec3(0.18, 0.12, 0.10), step(0.85, INSTANCE_CUSTOM.a) * (1.0 - UV.x));
	head_col = mix(head_col, vec3(0.98, 0.80, 0.16), step(0.25, INSTANCE_CUSTOM.a) * (1.0 - step(0.75, INSTANCE_CUSTOM.a)) * (1.0 - UV.x));
	v_col = mix(stem_col, head_col, smoothstep(0.32, 0.55, tip));
}

void fragment() {
	ALBEDO = clamp(v_col, vec3(0.0), vec3(1.0));
}
