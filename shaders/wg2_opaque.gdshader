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
uniform vec3 fog_color : source_color = vec3(0.58, 0.74, 0.86);
uniform float fog_start = 34.0;
uniform float fog_end = 64.0;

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
	v_fog_t = clamp(smoothstep(fog_start, fog_end, dist) * 0.84, 0.0, 0.84);
	vec3 eff_fog = mix(vec3(0.08, 0.10, 0.15), fog_color, v_cave_dim);

	float mw = texture(macro_wash, v_world_pos.xz * 0.012).r;
	float macro_mod = 0.94 + mw * 0.10;
	float ao = mix(0.46, 1.0, clamp(v_ao, 0.0, 1.0));
	vec3 ao_tint = mix(vec3(0.76, 0.82, 0.94), vec3(1.0), ao);
	vec3 base = tex * v_tint * macro_mod * ao * ao_tint;

	// Calm painterly Hytale emerald-sage foliage balance (zero acid-lime glare!)
	float g_excess = max(0.0, base.g - max(base.r, base.b));
	float luma = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(base, vec3(luma * 0.86, luma * 1.01, luma * 0.94), clamp(g_excess * 1.05, 0.0, 0.42));
	float yg = max(0.0, min(base.r, base.g) - base.b * 1.12);
	base.r -= yg * 0.13;
	base.g -= yg * 0.06;
	base.b += yg * 0.06;
	// Calm overly bright chartreuse-lime grass highlights into lush painterly Hytale sage-emerald
	float lime_k = clamp((base.g - max(base.r, base.b) * 0.90) * 1.9, 0.0, 1.0);
	base = mix(base, vec3(base.r * 0.88, base.g * 0.89, base.b * 1.08 + 0.03), lime_k * 0.45);
	ALBEDO = clamp(base, vec3(0.01), vec3(0.90));

	// Selective per-pixel emissive glow: ONLY bright crystal/molten vein pixels glow; host rock stays shaded!
	vec3 sel_emit = vec3(0.0);
	if (v_emissive > 0.5) {
		float c_max = max(tex.r, max(tex.g, tex.b));
		float c_min = min(tex.r, min(tex.g, tex.b));
		float c_sat = c_max - c_min;
		float glow_mask = smoothstep(0.20, 0.52, c_sat) * smoothstep(0.30, 0.66, c_max);
		float pulse = 0.88 + 0.12 * sin(TIME * 2.2 + v_world_pos.x * 0.7 + v_world_pos.z * 0.7);
		sel_emit = tex * glow_mask * 0.82 * pulse * (1.0 - v_fog_t);
	}
	EMISSION = eff_fog * v_fog_t + sel_emit;
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
}

uniform vec3 tod_light : source_color = vec3(0.90, 0.87, 0.80);
uniform vec3 tod_shadow : source_color = vec3(0.33, 0.39, 0.53);

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ndl = dot(NORMAL, LIGHT);
		float sun_face = smoothstep(-0.08, 0.32, ndl);
		float cloud_mod = 0.97 + 0.03 * sin(v_world_pos.x * 0.045 + v_world_pos.z * 0.032 + TIME * 0.14);
		float lit_mask = sun_face * ATTENUATION;
		vec3 sh_c = mix(tod_shadow * 0.58, tod_shadow, v_cave_dim);
		vec3 sn_c = mix(tod_light * 0.48, tod_light * cloud_mod, v_cave_dim);
		DIFFUSE_LIGHT += mix(sh_c, sn_c, lit_mask) * (1.0 - v_fog_t);
	} else {
		float ndl_p = max(dot(NORMAL, LIGHT), 0.20);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl_p * 0.34 * (1.0 - v_fog_t);
	}
}
