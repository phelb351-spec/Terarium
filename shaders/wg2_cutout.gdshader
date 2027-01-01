shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, cull_disabled;

// =========================================================================
// WORLDGEN V2 — CUTOUT VOXEL FOLIAGE SHADER WITH REAL DIRECTIONAL SHADOWS!
// =========================================================================

uniform sampler2DArray tex_array : source_color, filter_nearest, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.68, 0.84, 0.93);
uniform vec3 tod_light : source_color = vec3(0.95, 0.92, 0.84);
uniform vec3 tod_shadow : source_color = vec3(0.37, 0.42, 0.56);
uniform float fog_start = 36.0;
uniform float fog_end = 82.0;

varying vec3 v_world_pos;
varying vec3 v_tint;
varying float v_ao;
varying float v_layer;
varying float v_emissive;
varying float v_fog_t;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = TIME * 2.0 + wp.x * 0.55 + wp.z * 0.45 + wp.y * 0.35;
	vec3 w_disp = vec3(sin(ph) * 0.04, 0.0, cos(ph * 0.85) * 0.03);
	vec3 c0 = MODEL_MATRIX[0].xyz;
	vec3 c1 = MODEL_MATRIX[1].xyz;
	vec3 c2 = MODEL_MATRIX[2].xyz;
	VERTEX += vec3(
		dot(w_disp, c0) / max(dot(c0, c0), 1e-6),
		dot(w_disp, c1) / max(dot(c1, c1), 1e-6),
		dot(w_disp, c2) / max(dot(c2, c2), 1e-6)
	);
	v_world_pos = wp + w_disp;
	v_tint = COLOR.rgb;
	v_ao = COLOR.a;
	v_layer = UV2.x;
	v_emissive = UV2.y;
}

void fragment() {
	vec4 tex = texture(tex_array, vec3(UV, floor(v_layer + 0.5)));
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;

	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog_t = clamp(smoothstep(fog_start, fog_end, dist) * 0.92, 0.0, 0.92);
	float ao = mix(0.54, 1.0, clamp(v_ao, 0.0, 1.0));
	vec3 base = clamp(tex.rgb * v_tint * ao, vec3(0.01), vec3(0.96));

	if (v_emissive > 0.5) {
		ALBEDO = vec3(0.01);
		EMISSION = mix(base * 1.12, fog_color, v_fog_t);
	} else {
		ALBEDO = base;
		EMISSION = fog_color * v_fog_t;
	}
	ROUGHNESS = 0.96;
	SPECULAR = 0.0;
}

void light() {
	if (v_emissive <= 0.5) {
		if (LIGHT_IS_DIRECTIONAL) {
			float ndl = abs(dot(NORMAL, LIGHT));
			float wrap = smoothstep(-0.20, 0.72, ndl * 0.65 + 0.25);
			float lit_mask = wrap * mix(0.22, 1.0, ATTENUATION);
			DIFFUSE_LIGHT += mix(tod_shadow, tod_light, lit_mask) * (1.0 - v_fog_t);
		} else {
			DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (1.0 - v_fog_t) * 0.40;
		}
	}
}
