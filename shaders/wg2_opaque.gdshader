shader_type spatial;
render_mode ambient_light_disabled, fog_disabled;

// =========================================================================
// WORLDGEN V2 — OPAQUE HYTALE VOXEL SHADER WITH REAL DIRECTIONAL SHADOWS!
// - Reads real DirectionalLight3D shadow map via ATTENUATION in light()!
// - Rich cool-teal/indigo shadow bounce vs warm golden sunlight (NO neon glare!)
// - Texture2DArray 64x64 (2x2 blocks) for zero Greedy Meshing bleeding
// - Baked 4-corner smooth voxel AO (COLOR.a) + subtle drifting cloud shadows
// =========================================================================

uniform sampler2DArray tex_array : source_color, filter_nearest, repeat_enable;
uniform sampler2D macro_wash : source_color, filter_linear, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.68, 0.84, 0.93);
uniform float fog_start = 36.0;
uniform float fog_end = 82.0;

varying vec3 v_world_pos;
varying vec3 v_tint;
varying float v_ao;
varying float v_layer;
varying float v_emissive;
varying float v_fog_t;
varying float v_cave_dim;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_tint = COLOR.rgb;
	v_ao = COLOR.a;
	v_layer = UV2.x;
	v_emissive = UV2.y;
	v_cave_dim = smoothstep(14.0, 30.0, v_world_pos.y);
}

void fragment() {
	vec3 tex = texture(tex_array, vec3(UV, floor(v_layer + 0.5))).rgb;
	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog_t = clamp(smoothstep(fog_start, fog_end, dist) * 0.92, 0.0, 0.92);
	vec3 eff_fog = mix(vec3(0.08, 0.11, 0.17), fog_color, v_cave_dim);

	if (v_emissive > 0.5) {
		float pulse = 0.96 + 0.08 * sin(TIME * 2.4 + v_world_pos.x + v_world_pos.z);
		vec3 glow = clamp(tex * v_tint * 1.15 * pulse, vec3(0.0), vec3(1.0));
		ALBEDO = vec3(0.01);
		EMISSION = mix(glow, eff_fog, v_fog_t);
	} else {
		float mw = texture(macro_wash, v_world_pos.xz * 0.012).r;
		float macro_mod = 0.93 + mw * 0.12;
		float ao = mix(0.50, 1.0, clamp(v_ao, 0.0, 1.0));
		vec3 ao_tint = mix(vec3(0.80, 0.85, 0.96), vec3(1.0), ao);
		vec3 base = tex * v_tint * macro_mod * ao * ao_tint;
		// Tame harsh yellow-lime saturation into calm painterly Hytale emerald-sage
		float g_excess = max(0.0, base.g - max(base.r, base.b));
		float luma = dot(base, vec3(0.299, 0.587, 0.114));
		base = mix(base, vec3(luma * 0.88, luma * 1.03, luma * 0.95), clamp(g_excess * 0.90, 0.0, 0.34));
		float yg = max(0.0, min(base.r, base.g) - base.b * 1.15);
		base.r -= yg * 0.11;
		base.g -= yg * 0.05;
		base.b += yg * 0.07;
		ALBEDO = clamp(base, vec3(0.01), vec3(0.96));
		EMISSION = eff_fog * v_fog_t;
	}
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
}

uniform vec3 tod_light : source_color = vec3(0.95, 0.92, 0.84);
uniform vec3 tod_shadow : source_color = vec3(0.37, 0.42, 0.56);

void light() {
	if (v_emissive <= 0.5) {
		if (LIGHT_IS_DIRECTIONAL) {
			float ndl = dot(NORMAL, LIGHT);
			float sun_face = smoothstep(-0.08, 0.32, ndl);
			float cloud_mod = 0.97 + 0.03 * sin(v_world_pos.x * 0.045 + v_world_pos.z * 0.032 + TIME * 0.14);
			float lit_mask = sun_face * ATTENUATION;
			vec3 sh_c = mix(tod_shadow * 0.65, tod_shadow, v_cave_dim);
			vec3 sn_c = mix(tod_light * 0.55, tod_light * cloud_mod, v_cave_dim);
			DIFFUSE_LIGHT += mix(sh_c, sn_c, lit_mask) * (1.0 - v_fog_t);
		} else {
			float ndl_p = max(dot(NORMAL, LIGHT), 0.22);
			DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl_p * 0.42 * (1.0 - v_fog_t);
		}
	}
}
