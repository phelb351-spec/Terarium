shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.7 — DELICATE ROUNDED WILDFLOWERS (EXACT Prints 1 & 3!)
// - Tiny crisp rounded dots (white daisies, golden buttercups, blue forget-me-nots)
//   and soft rounded red poppies w/ tiny crisp dark center dot!
// - ZERO giant flat diamond squares!
// =========================================================================

uniform float wind_strength = 0.19;
uniform float fade_start = 48.0;
uniform float fade_end = 82.0;

varying vec3 v_col;
varying float v_r;
varying float v_is_poppy;
varying float v_has_gold;

void vertex() {
	float tip = clamp(UV.y, 0.0, 1.0);
	v_r = clamp(UV.x, 0.0, 1.0); // 0 = exact blossom center, 1 = rounded petal edge
	v_is_poppy = step(0.85, INSTANCE_CUSTOM.a);
	v_has_gold = step(0.25, INSTANCE_CUSTOM.a) * (1.0 - step(0.75, INSTANCE_CUSTOM.a));

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX *= dist_scale;

	float wave = sin(TIME * 1.65 + inst_world.x * 0.09 + inst_world.z * 0.07);
	float bend = tip * tip * dist_scale;
	VERTEX.x += wave * wind_strength * bend;
	VERTEX.z += wave * wind_strength * 0.45 * bend;

	v_col = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 col = v_col * mix(0.88, 1.06, v_r);
	// Tiny crisp center eye ONLY inside inner 26% of blossom (NO giant black squares!)
	float eye = 1.0 - smoothstep(0.16, 0.28, v_r);
	col = mix(col, vec3(0.12, 0.07, 0.06), eye * v_is_poppy);
	col = mix(col, vec3(0.98, 0.78, 0.14), eye * v_has_gold);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
}
