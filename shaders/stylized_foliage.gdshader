shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.10 — CRISP 2-TONE CEL-SHADED GHIBLI / GENSHIN TREE CANOPIES!
// - Deep cool teal-blue shaded undersides (0.42!) vs warm sunlit crowns!
// - Real anime cel terminator so trees have rich depth & NEVER look flat!
// =========================================================================

uniform vec3 shadow_tint : source_color = vec3(0.42, 0.66, 0.88);
uniform vec3 sun_tint : source_color = vec3(1.08, 1.03, 0.84);
uniform vec3 rim_color : source_color = vec3(0.78, 0.94, 0.44);
uniform vec3 fog_color : source_color = vec3(0.54, 0.80, 0.99);
uniform float wind_strength = 0.16;
uniform float wind_speed = 1.6;
uniform float darken_bottom = 0.34;

const vec3 SUN_DIR = vec3(0.68, 0.62, 0.38);

varying vec3 v_col;
varying vec3 v_local;
varying float v_lit;
varying float v_rim;
varying float v_fog;

void vertex() {
	v_local = VERTEX;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ht = clamp(UV.y, 0.0, 1.0);

	float wave = sin(TIME * wind_speed + wp.x * 0.16 + wp.z * 0.13 + VERTEX.y * 0.4) * wind_strength * ht;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.55;

	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 sdir = normalize(SUN_DIR);
	float ndl = dot(wn, sdir);
	v_lit = smoothstep(-0.18, 0.42, ndl);

	vec3 vdir = normalize(CAMERA_POSITION_WORLD - wp);
	float fres = pow(1.0 - clamp(abs(dot(wn, vdir)), 0.0, 1.0), 2.4);
	v_rim = fres * smoothstep(0.10, 0.60, ndl) * ht * 0.20;

	float ao = mix(1.0 - darken_bottom, 1.04, ht);
	v_col = COLOR.rgb * ao;

	float cam_d = length(wp - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 185.0) / 290.0, 0.0, 0.78);
}

void fragment() {
	float f1 = sin(v_local.x * 2.4 + v_local.z * 1.9) * cos(v_local.y * 2.2 - v_local.x * 1.7);
	float f2 = sin(v_local.y * 4.2 + v_local.z * 3.8 + v_local.x * 3.1) * 0.5 + 0.5;
	float dapple = clamp(0.92 + f1 * 0.11 + (f2 - 0.5) * 0.12, 0.80, 1.10);

	// Crisp 2-tone cel step (Card #4 trees!) -> dramatic cool shadow underside vs sunlit top!
	float lit_val = clamp(v_lit + f1 * 0.15, 0.0, 1.0);
	float cel = smoothstep(0.32, 0.62, lit_val);
	float shade_step = mix(0.44, 1.06, cel);
	vec3 tint = mix(shadow_tint, sun_tint, cel);

	vec3 col = v_col * dapple * shade_step * tint + rim_color * v_rim;
	col = clamp(col, vec3(0.0), vec3(0.94));
	ALBEDO = mix(col, fog_color, v_fog);
}
