shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.10 — DELICATE WILDFLOWERS w/ BAKED CAST SHADOW SUPPORT
// =========================================================================

uniform sampler2D shadow_map : filter_linear, repeat_disable;
uniform vec4 shadow_rect = vec4(-110.0, -110.0, 0.004545, 220.0);
uniform float wind_strength = 0.22;
uniform float fade_start = 46.0;
uniform float fade_end = 78.0;

varying vec3 v_col;
varying float v_r;
varying float v_is_poppy;
varying float v_has_gold;

void vertex() {
	float tip = clamp(UV.y, 0.0, 1.0);
	v_r = clamp(UV.x, 0.0, 1.0);
	v_is_poppy = step(0.85, INSTANCE_CUSTOM.a);
	v_has_gold = step(0.25, INSTANCE_CUSTOM.a) * (1.0 - step(0.75, INSTANCE_CUSTOM.a));

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX *= dist_scale;

	float wave = sin(TIME * 1.75 + inst_world.x * 0.085 + inst_world.z * 0.068);
	float bend = tip * tip * dist_scale;
	VERTEX.x += wave * wind_strength * bend;
	VERTEX.z += wave * wind_strength * 0.45 * bend;

	vec2 sh_uv = (inst_world.xz - shadow_rect.xy) * shadow_rect.z;
	float cast_lit = 1.0;
	if (sh_uv.x > 0.01 && sh_uv.x < 0.99 && sh_uv.y > 0.01 && sh_uv.y < 0.99) {
		cast_lit = smoothstep(0.30, 0.66, texture(shadow_map, sh_uv).r);
	}
	vec3 sh_tint = mix(vec3(0.56, 0.72, 0.88), vec3(1.04, 1.02, 0.94), cast_lit);
	v_col = INSTANCE_CUSTOM.rgb * sh_tint;
}

void fragment() {
	vec3 col = v_col * mix(0.88, 1.06, v_r);
	float eye = 1.0 - smoothstep(0.16, 0.28, v_r);
	col = mix(col, vec3(0.12, 0.07, 0.06), eye * v_is_poppy);
	col = mix(col, vec3(0.98, 0.78, 0.14), eye * v_has_gold);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.98));
}
