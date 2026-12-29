shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.10 — ZELDA BOTW / GENSHIN CEL-SHADED CURVED GRASS TUFTS!
// - Crisp 2-tone cel shading using curved tuft normals + baked cast shadows!
// - Rich cool emerald-teal shadow color under trees, bushes, cliffs & clouds
//   vs warm sunlit pastel green & light pastel yellow-green arching tips!
// - Interactive Hero Stone bending + contact shadow right onto the blades!
// =========================================================================

uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;
uniform sampler2D shadow_map : filter_linear, repeat_disable;
uniform vec4 shadow_rect = vec4(-110.0, -110.0, 0.004545, 220.0);
uniform vec3 hero_pos = vec3(0.0, -100.0, 0.0);

// Sunlit Pastel Green & Light Pastel Yellow-Green (Zelda BOTW / Genshin Card #4!)
uniform vec3 sun_base : source_color = vec3(0.28, 0.62, 0.22);
uniform vec3 sun_mid : source_color = vec3(0.48, 0.82, 0.28);
uniform vec3 sun_tip : source_color = vec3(0.78, 0.94, 0.39);

// Rich Lush Cool Emerald Shadow (when under trees, cliffs, bushes or clouds!)
uniform vec3 sh_base : source_color = vec3(0.14, 0.38, 0.24);
uniform vec3 sh_mid : source_color = vec3(0.24, 0.56, 0.29);
uniform vec3 sh_tip : source_color = vec3(0.38, 0.70, 0.34);

uniform vec3 fog_color : source_color = vec3(0.54, 0.80, 0.99);

const vec3 SUN_DIR = vec3(0.68, 0.62, 0.38);

uniform float wind_strength = 0.26;
uniform float fade_start = 34.0;
uniform float fade_end = 56.0;

varying vec3 v_col;
varying float v_fog;

void vertex() {
	float tip = clamp(UV.y, 0.0, 1.0);
	float stroke_shade = clamp(UV.x, 0.0, 1.0);

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 vert_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX.y *= dist_scale;

	// Sweeping ocean-like procedural wind waves (Zelda BOTW / Genshin!)
	float wave1 = sin(TIME * 1.75 + inst_world.x * 0.085 + inst_world.z * 0.068);
	float wave2 = sin(TIME * 3.10 + inst_world.x * 0.24 - inst_world.z * 0.20) * 0.32;
	float gust = wave1 * 0.72 + wave2 * 0.28;
	float wind_crest = smoothstep(0.46, 0.94, wave1 * 0.5 + 0.5);

	float bend = tip * tip * dist_scale;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.45 * bend;

	// Hero Stone interactive grass parting + contact shadow right onto blades!
	vec2 to_blade = vert_world.xz - hero_pos.xz;
	float hdist = length(to_blade);
	float hero_push = (1.0 - smoothstep(0.35, 1.30, hdist)) * tip * dist_scale;
	if (hero_push > 0.001) {
		vec2 pdir = (hdist > 0.01) ? (to_blade / hdist) : vec2(1.0, 0.0);
		VERTEX.x += pdir.x * hero_push * 0.48;
		VERTEX.z += pdir.y * hero_push * 0.48;
		VERTEX.y -= hero_push * 0.16;
	}
	float hero_sh = smoothstep(0.40, 1.15, length((vert_world.xz - (hero_pos.xz + vec2(-0.34, -0.20)))));

	// Sample baked WorldShadowMap (real tree, bush, rock & cliff cast shadows!)
	vec2 sh_uv = (vert_world.xz - shadow_rect.xy) * shadow_rect.z;
	float cast_lit = 1.0;
	if (sh_uv.x > 0.01 && sh_uv.x < 0.99 && sh_uv.y > 0.01 && sh_uv.y < 0.99) {
		cast_lit = smoothstep(0.30, 0.66, texture(shadow_map, sh_uv).r);
	}

	// Broad sweeping cloud shadow bands so the sun NEVER washes everything flat!
	vec2 c_uv = inst_world.xz * 0.0044 + vec2(TIME * 0.006, TIME * 0.003);
	float cloud_lit = smoothstep(0.28, 0.60, texture(macro_wash, c_uv).r);

	// Macro warm/cool meadow hue variation
	vec2 wash_rg = texture(macro_wash, inst_world.xz * 0.0095).rg;
	float meadow_t = smoothstep(0.14, 0.86, wash_rg.r * 0.65 + wash_rg.g * 0.35);

	// Real 3D tuft normal cel-shading (crisp sunlit side vs cool shaded underside!)
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(wn, normalize(SUN_DIR));
	float blade_cel = smoothstep(-0.08, 0.34, ndl);

	// Total illumination combining real cast shadows, clouds, hero contact shadow & blade angle
	float env_lit = min(cast_lit, hero_sh) * mix(0.46, 1.0, cloud_lit);
	float cel_lit = clamp(env_lit * mix(0.68, 1.08, blade_cel), 0.0, 1.0);
	float cel_step = smoothstep(0.32, 0.68, cel_lit);

	// Sunlit 3-band curved blade gradient (deep base -> pastel green mid -> luminous pastel tip!)
	vec3 lit_col = mix(sun_base, sun_mid, smoothstep(0.0, 0.56, tip));
	lit_col = mix(lit_col, sun_tip, smoothstep(0.44, 0.98, tip) * (0.68 + 0.32 * meadow_t));
	lit_col = mix(lit_col, sun_tip * 1.05, wind_crest * tip * 0.36);

	// Cool shaded 3-band curved blade gradient (Zelda BOTW / Genshin shadow grass!)
	vec3 dark_col = mix(sh_base, sh_mid, smoothstep(0.0, 0.58, tip));
	dark_col = mix(dark_col, sh_tip, smoothstep(0.48, 1.0, tip));

	// Crisp cel transition between sunlit & shadowed grass + gentle per-blade variety
	float stroke_mult = mix(0.92, 1.08, stroke_shade);
	v_col = mix(dark_col, lit_col, cel_step) * stroke_mult;
	v_fog = clamp((cam_dist - 185.0) / 290.0, 0.0, 0.78);
}

void fragment() {
	ALBEDO = mix(clamp(v_col, vec3(0.0), vec3(0.95)), fog_color, v_fog);
}
