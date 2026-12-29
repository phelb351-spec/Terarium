shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.10 — CEL-SHADED ZELDA / GENSHIN TERRAIN + BAKED CAST SHADOWS!
// - Samples WorldShadowMap per-fragment for razor-clean tree, bush & cliff
//   cast shadows across meadows, trails & hillsides!
// - High-contrast warm golden sunlight vs deep restful cool teal-blue shadow
//   (cures flat "sun hitting everything" look completely!)
// - Cozy sunlit golden-tan winding meadow path (Card #4!)
// =========================================================================

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;
uniform sampler2D shadow_map : filter_linear, repeat_disable;
uniform vec4 shadow_rect = vec4(-110.0, -110.0, 0.004545, 220.0);

// Sunlit Pastel Green & Cool Shadowed Emerald matching stylized_grass.gdshader 1:1!
uniform vec3 meadow_cool : source_color = vec3(0.32, 0.68, 0.25);
uniform vec3 meadow_mid : source_color = vec3(0.44, 0.80, 0.28);
uniform vec3 meadow_sun : source_color = vec3(0.68, 0.90, 0.36);
uniform vec3 fog_color : source_color = vec3(0.54, 0.80, 0.99);

const vec3 SUN_DIR = vec3(0.68, 0.62, 0.38);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;
varying float v_rock_mask;
varying float v_peak_t;
varying float v_fog;
varying float v_sun_ndl;
varying float v_cloud_lit;
varying float v_meadow_t;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;

	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	v_rock_mask = clamp(smoothstep(0.13, 0.28, slope) + COLOR.g, 0.0, 1.0);
	v_peak_t = smoothstep(26.0, 58.0, v_world_pos.y);

	float cam_d = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 185.0) / 290.0, 0.0, 0.78);

	v_sun_ndl = dot(v_world_normal, normalize(SUN_DIR));

	vec2 wash_rg = texture(macro_wash, v_world_pos.xz * 0.0095).rg;
	v_meadow_t = smoothstep(0.14, 0.86, wash_rg.r * 0.65 + wash_rg.g * 0.35);

	// Sweeping dramatic cloud shadow bands matching stylized_grass.gdshader 1:1!
	vec2 c_uv = v_world_pos.xz * 0.0044 + vec2(TIME * 0.006, TIME * 0.003);
	v_cloud_lit = smoothstep(0.28, 0.60, texture(macro_wash, c_uv).r);
}

void fragment() {
	// Sample baked WorldShadowMap (real tree, bush, rock & cliff cast shadows!)
	vec2 sh_uv = (v_world_pos.xz - shadow_rect.xy) * shadow_rect.z;
	float cast_lit = 1.0;
	if (sh_uv.x > 0.01 && sh_uv.x < 0.99 && sh_uv.y > 0.01 && sh_uv.y < 0.99) {
		cast_lit = smoothstep(0.30, 0.66, texture(shadow_map, sh_uv).r);
	}

	float dir_cel = smoothstep(-0.08, 0.28, v_sun_ndl);
	float env_lit = min(dir_cel, cast_lit) * mix(0.48, 1.0, v_cloud_lit);
	float cel_lit = smoothstep(0.30, 0.66, env_lit);

	// High-contrast cel warm sunlight vs cool restful sky-teal shadow!
	vec3 cel_tint = mix(vec3(0.46, 0.68, 0.86), vec3(1.06, 1.02, 0.88), cel_lit);
	float cel_lum = mix(0.62, 1.04, cel_lit);

	vec2 grass_uv = v_world_pos.xz * 0.13;
	vec3 grass_tex = texture(grass_albedo, grass_uv).rgb;

	float wind_w = sin(TIME * 1.75 + v_world_pos.x * 0.085 + v_world_pos.z * 0.068) * 0.5 + 0.5;
	float wind_band = smoothstep(0.50, 0.94, wind_w) * 0.18;

	vec3 grass_pal = mix(meadow_cool, meadow_mid, clamp(v_meadow_t * 1.45, 0.0, 1.0));
	grass_pal = mix(grass_pal, meadow_sun, clamp((v_meadow_t - 0.34) * 1.55, 0.0, 1.0));
	vec3 grass = mix(grass_pal, grass_tex * vec3(1.04, 1.08, 0.96), 0.20);
	grass = mix(grass, meadow_sun * 1.05, wind_band * cel_lit);

	vec3 col = grass * cel_lum * cel_tint;

	// Cozy golden-tan dirt meadow trail (Card #4!) encoded in COLOR.a
	float trail_t = clamp(v_color.a, 0.0, 1.0);
	if (trail_t > 0.02) {
		vec3 dirt = texture(sand_albedo, v_world_pos.xz * 0.11).rgb;
		dirt = mix(dirt * vec3(0.92, 0.78, 0.56), vec3(0.76, 0.64, 0.45), 0.38);
		col = mix(col, dirt * cel_lum * cel_tint, trail_t * 0.88);
	}

	// Warm sandy lake & river shores
	float sand_t = clamp(v_color.r, 0.0, 1.0);
	if (sand_t > 0.01) {
		float wet_t = clamp(v_color.b, 0.0, 1.0);
		vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.09).rgb;
		sand = mix(sand * vec3(1.04, 0.94, 0.76), vec3(0.86, 0.78, 0.60), 0.35);
		sand *= mix(vec3(1.0), vec3(0.64, 0.58, 0.50), wet_t);
		col = mix(col, sand * cel_lum * cel_tint, sand_t);
	}

	// Crisp 2-tone cel-shaded rocky cliffs & sky-tinted alpine peaks (Card #4 left cliff!)
	float rock_t = v_rock_mask;
	if (rock_t > 0.01) {
		vec3 wn = abs(v_world_normal);
		vec2 rock_uv = (wn.x > wn.z) ? v_world_pos.zy * 0.038 : v_world_pos.xy * 0.038;
		vec3 rock_tex = texture(rock_albedo, rock_uv).rgb;

		float strata = sin(v_world_pos.y * 0.90 + rock_tex.r * 3.2) * 0.5 + 0.5;
		vec3 cliff_base = mix(rock_tex * vec3(0.84, 0.88, 0.94), vec3(0.62, 0.67, 0.75), 0.40);
		cliff_base *= mix(0.90, 1.08, strata);
		vec3 alpine_slate = mix(vec3(0.54, 0.65, 0.79), vec3(0.74, 0.81, 0.88), v_meadow_t);
		vec3 rock = mix(cliff_base, alpine_slate, v_peak_t);

		// Strong 2-tone anime/Genshin cliff shadow plane vs sunlit plane!
		float r_lit = smoothstep(0.24, 0.58, min(smoothstep(-0.04, 0.28, v_sun_ndl), mix(0.65, 1.0, cast_lit)));
		float r_shade = mix(0.46, 1.08, r_lit);
		vec3 r_tint = mix(vec3(0.58, 0.74, 1.04), vec3(1.06, 1.02, 0.90), r_lit);
		rock *= r_shade * r_tint;

		col = mix(col, rock, rock_t);

		float ledge = smoothstep(0.70, 0.84, v_world_normal.y) * (1.0 - smoothstep(42.0, 74.0, v_world_pos.y));
		col = mix(col, grass * cel_lum * cel_tint, ledge * 0.92);
	}

	ALBEDO = mix(clamp(col, vec3(0.0), vec3(0.95)), fog_color, v_fog);
}
