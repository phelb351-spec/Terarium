shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.7 — LEAF-DAPPLED PAINTERLY GHIBLI FOLIAGE (ZERO PLASTIC!)
// - Cheap procedural watercolor leaf-brush dappling breaks up smooth spheres!
// - Strong warm sunlit top-right crown vs rich cool teal-blue shadow underside!
// =========================================================================

uniform vec3 shadow_tint : source_color = vec3(0.42, 0.64, 0.84);
uniform vec3 sun_tint : source_color = vec3(1.14, 1.06, 0.78);
uniform vec3 fog_color : source_color = vec3(0.46, 0.74, 0.96);
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.5;
uniform float darken_bottom = 0.30;

const vec3 SUN_DIR = vec3(0.54, 0.66, 0.52);

varying vec3 v_col;
varying vec3 v_local;
varying float v_lit;
varying float v_fog;

void vertex() {
	v_local = VERTEX;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ht = clamp(UV.y, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wp.x * 0.14 + wp.z * 0.11) * wind_strength * ht;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.55;

	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(wn, normalize(SUN_DIR));
	float band = smoothstep(-0.18, 0.42, ndl);
	v_lit = band;
	float ao = mix(1.0 - darken_bottom, 1.12, ht);
	v_col = COLOR.rgb * ao;

	float cam_d = length(wp - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 180.0) / 290.0, 0.0, 0.74);
}

void fragment() {
	// Soft organic painterly leaf-clump dappling (no striping!)
	float d1 = sin(v_local.x * 1.9 + v_local.z * 1.5) * cos(v_local.y * 1.8 - v_local.x * 1.4);
	float d2 = sin(v_local.y * 3.1 + v_local.z * 2.9 + v_local.x * 2.2) * 0.5 + 0.5;
	float dapple = clamp(0.88 + d1 * 0.14 + (d2 - 0.5) * 0.12, 0.76, 1.14);

	float lit_val = clamp(v_lit + d1 * 0.18, 0.0, 1.0);
	float shade_step = mix(0.46, 1.10, smoothstep(0.22, 0.76, lit_val));
	vec3 tint = mix(shadow_tint, sun_tint, smoothstep(0.24, 0.78, lit_val));
	vec3 col = clamp(v_col * dapple * shade_step * tint, vec3(0.0), vec3(1.0));
	ALBEDO = mix(col, fog_color, v_fog);
}
