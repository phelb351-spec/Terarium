shader_type spatial;
render_mode ambient_light_disabled, fog_disabled;

// =========================================================================
// TERARIUM — HYTALE TRUNKS, BRANCHES, RUINS & HERO CUBE SHADER (REAL SHADOWS!)
// =========================================================================

uniform sampler2D atlas_tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D macro_wash : source_color, filter_linear, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.56, 0.82, 0.96);
uniform vec3 tod_light : source_color = vec3(1.02, 0.97, 0.87);
uniform vec3 tod_shadow : source_color = vec3(0.36, 0.47, 0.59);
uniform float fog_start = 74.0;
uniform float fog_end = 158.0;
uniform float macro_strength : hint_range(0.0, 1.0) = 0.45;

varying vec3 v_world_pos;
varying vec3 v_tint;
varying float v_ao;
varying float v_fog_t;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_tint = COLOR.rgb;
	v_ao = COLOR.a;
}

void fragment() {
	vec3 tex = texture(atlas_tex, UV).rgb;
	float mw = texture(macro_wash, v_world_pos.xz * 0.014).r;
	float macro_mod = mix(1.0, 0.93 + mw * 0.14, macro_strength);
	float ao = mix(0.48, 1.0, clamp(v_ao, 0.0, 1.0));
	vec3 ao_tint = mix(vec3(0.82, 0.88, 0.94), vec3(1.0), ao);

	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog_t = clamp(smoothstep(fog_start, fog_end, dist) * 0.86, 0.0, 0.86);

	ALBEDO = clamp(tex * v_tint * macro_mod * ao * ao_tint, vec3(0.01), vec3(1.0));
	EMISSION = fog_color * v_fog_t;
	ROUGHNESS = 0.92;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = dot(NORMAL, LIGHT);
		float sun_face = smoothstep(-0.10, 0.34, ndl);
		float lit_mask = sun_face * ATTENUATION;
		DIFFUSE_LIGHT += mix(tod_shadow, tod_light, lit_mask) * (1.0 - v_fog_t);
	} else {
		float ndl = max(dot(NORMAL, LIGHT), 0.22);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * (1.0 - v_fog_t) * 0.42;
	}
}
