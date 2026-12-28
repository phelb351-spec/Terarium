shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.6 — UNSHADED GHIBLI FOLIAGE (ZERO DirectionalLight3D / FAST!)
// =========================================================================

uniform vec3 shadow_tint : source_color = vec3(0.62, 0.78, 0.90);
uniform vec3 sun_tint : source_color = vec3(1.06, 1.02, 0.88);
uniform vec3 fog_color : source_color = vec3(0.44, 0.72, 0.96);
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.5;
uniform float darken_bottom = 0.22;

const vec3 SUN_DIR = vec3(0.50, 0.72, 0.48);

varying vec3 v_col;
varying float v_fog;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ht = clamp(UV.y, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wp.x * 0.14 + wp.z * 0.11) * wind_strength * ht;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.55;

	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(wn, normalize(SUN_DIR)) * 0.55 + 0.45;
	float band = smoothstep(0.18, 0.65, ndl);
	float lit = mix(0.58, 1.04, band);
	vec3 tint = mix(shadow_tint, sun_tint, band);
	float ao = mix(1.0 - darken_bottom, 1.06, ht);
	v_col = clamp(COLOR.rgb * ao * lit * tint, vec3(0.0), vec3(1.0));

	float cam_d = length(wp - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 180.0) / 290.0, 0.0, 0.72);
}

void fragment() {
	ALBEDO = mix(v_col, fog_color, v_fog);
}
