shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM — HYTALE ALPHA-SCISSOR FOLIAGE, BUSHES & GRASS WITH REAL SHADOWS!
// - Casts REAL dappled canopy shadows onto the meadow via ALPHA_SCISSOR_THRESHOLD!
// - Receives real directional shadows so shaded grass & lower leaves sink into
//   rich cool forest-teal shadow instead of looking flat & oversaturated!
// =========================================================================

uniform sampler2D atlas_tex : source_color, filter_nearest, repeat_disable;
uniform vec3 hero_pos = vec3(0.0, -999.0, 0.0);
uniform float wind_strength = 0.065;
uniform float hero_push = 0.0;
uniform float fade_start = 48.0;
uniform float fade_end = 74.0;
uniform vec3 fog_color : source_color = vec3(0.56, 0.82, 0.96);
uniform float fog_start = 74.0;
uniform float fog_end = 158.0;
uniform float emissive_boost = 0.0;

varying vec3 v_world_pos;
varying vec3 v_tint;
varying float v_tip;
varying float v_fog_t;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway_w = COLOR.a;

	float phase = TIME * 2.0 + wp.x * 0.42 + wp.z * 0.35 + wp.y * 0.25;
	vec3 w_disp = vec3(
		sin(phase) * wind_strength * sway_w,
		0.0,
		cos(phase * 0.83 + 1.1) * wind_strength * 0.65 * sway_w
	);

	if (hero_push > 0.01 && sway_w > 0.05) {
		vec2 d = wp.xz - hero_pos.xz;
		float dist = length(d);
		float dy = abs(wp.y - hero_pos.y);
		if (dist < 1.35 && dy < 1.4 && dist > 0.001) {
			float push = (1.0 - dist / 1.35) * hero_push * sway_w;
			vec2 dir = d / dist;
			w_disp.x += dir.x * push * 0.55;
			w_disp.z += dir.y * push * 0.55;
			w_disp.y -= push * 0.22;
		}
	}

	// Apply displacement in object space without expensive 4x4 inverse() so shadow pass matches 100%!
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
	v_tip = sway_w;
}

void fragment() {
	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	if (fade_end > 1.0 && dist > fade_end) {
		discard;
	}
	vec4 tex = texture(atlas_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.44;

	v_fog_t = clamp(smoothstep(fog_start, fog_end, dist) * 0.86, 0.0, 0.86);
	vec3 base = clamp(tex.rgb * v_tint, vec3(0.01), vec3(1.0));
	ALBEDO = base;
	EMISSION = fog_color * v_fog_t + base * emissive_boost * (1.0 - v_fog_t);
	ROUGHNESS = 0.96;
	SPECULAR = 0.0;
}

uniform vec3 tod_light : source_color = vec3(1.0, 0.96, 0.85);
uniform vec3 tod_shadow : source_color = vec3(0.28, 0.40, 0.52);

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = abs(dot(NORMAL, LIGHT));
		float wrap = smoothstep(-0.18, 0.72, ndl * 0.62 + 0.24 + v_tip * 0.12);
		float sh = mix(0.06, 1.0, ATTENUATION);
		float lit_mask = wrap * sh;
		DIFFUSE_LIGHT += mix(tod_shadow, tod_light, lit_mask) * (1.0 - v_fog_t);
	} else {
		float ndl_p = max(abs(dot(NORMAL, LIGHT)), 0.30);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl_p * 0.40 * (1.0 - v_fog_t);
	}
}
