shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.8 — MATTE GHIBLI MEADOW (NO GLOW + FAST VERTEX CLOUD SHADOW!)
// - Balanced max luminance (<0.92) => ZERO bloom/glow blowout!
// - Cloud shadows moved to vertex() => saves 2 fragment texture taps/pixel!
// =========================================================================

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_sun : source_color = vec3(0.45, 0.69, 0.25);
uniform vec3 meadow_mid : source_color = vec3(0.28, 0.59, 0.24);
uniform vec3 meadow_cool : source_color = vec3(0.18, 0.45, 0.26);
uniform vec3 fog_color : source_color = vec3(0.46, 0.74, 0.96);

const vec3 SUN_DIR = vec3(0.54, 0.66, 0.52);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;
varying float v_rock_mask;
varying float v_peak_t;
varying float v_fog;
varying float v_lit;
varying float v_cloud_lit;
varying float v_meadow_t;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	v_rock_mask = clamp(smoothstep(0.16, 0.34, slope) + COLOR.g, 0.0, 1.0);
	v_peak_t = smoothstep(22.0, 50.0, v_world_pos.y);

	float cam_d = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 180.0) / 290.0, 0.0, 0.74);

	float ndl = dot(v_world_normal, normalize(SUN_DIR));
	v_lit = mix(0.60, 0.96, smoothstep(-0.18, 0.28, ndl));

	// Cloud shadow & macro meadow variation computed PER-VERTEX (huge mobile fragment speedup!)
	vec2 wash_rg = texture(macro_wash, v_world_pos.xz * 0.0085).rg;
	v_meadow_t = smoothstep(0.16, 0.84, wash_rg.r * 0.68 + wash_rg.g * 0.32);

	vec2 c_uv = v_world_pos.xz * 0.0050 + vec2(TIME * 0.007, TIME * 0.0035);
	float cloud_n = texture(macro_wash, c_uv).r;
	v_cloud_lit = smoothstep(0.12, 0.40, cloud_n);
}

void fragment() {
	vec2 grass_uv = v_world_pos.xz * 0.115;
	vec3 grass_tex = texture(grass_albedo, grass_uv).rgb;

	float wind_w = sin(TIME * 1.55 + v_world_pos.x * 0.085 + v_world_pos.z * 0.068) * 0.5 + 0.5;
	float wind_band = smoothstep(0.60, 0.96, wind_w) * 0.08;

	vec3 grass_pal = mix(meadow_cool, meadow_mid, clamp(v_meadow_t * 1.5, 0.0, 1.0));
	grass_pal = mix(grass_pal, meadow_sun, clamp((v_meadow_t - 0.38) * 1.6, 0.0, 1.0));
	vec3 grass = mix(grass_pal, grass_tex * vec3(0.84, 0.88, 0.74), 0.44);
	grass = mix(grass, meadow_sun, wind_band * v_cloud_lit);

	// Soft cool-blue shadow pool vs crisp matte daylight (NO dark mud, NO glow!)
	vec3 c_tint = mix(vec3(0.84, 0.91, 0.98), vec3(1.00, 0.98, 0.92), v_cloud_lit);
	grass *= mix(0.89, 1.00, v_cloud_lit) * c_tint;

	vec3 col = grass;

	float sand_t = clamp(v_color.r, 0.0, 1.0);
	if (sand_t > 0.01) {
		float wet_t = clamp(v_color.b, 0.0, 1.0);
		vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.08).rgb;
		sand *= mix(vec3(0.86, 0.79, 0.65), vec3(0.54, 0.47, 0.37), wet_t);
		sand *= mix(0.84, 0.98, v_cloud_lit) * c_tint;
		col = mix(col, sand, sand_t);
	}

	float rock_t = v_rock_mask;
	if (rock_t > 0.01) {
		vec3 wn = abs(v_world_normal);
		vec2 rock_uv = (wn.x > wn.z) ? v_world_pos.zy * 0.036 : v_world_pos.xy * 0.036;
		vec3 rock_tex = texture(rock_albedo, rock_uv).rgb;
		vec3 cliff_col = mix(rock_tex * vec3(0.70, 0.73, 0.78), vec3(0.45, 0.49, 0.56), 0.36);
		vec3 alpine_slate = mix(vec3(0.39, 0.45, 0.54), vec3(0.56, 0.60, 0.67), v_meadow_t);
		vec3 rock = mix(cliff_col, alpine_slate, v_peak_t);
		col = mix(col, rock, rock_t);

		float ledge = smoothstep(0.74, 0.88, v_world_normal.y) * (1.0 - smoothstep(32.0, 62.0, v_world_pos.y));
		col = mix(col, grass, ledge * 0.82);
	}

	vec3 dir_tint = mix(vec3(0.68, 0.78, 0.94), vec3(1.01, 0.99, 0.92), clamp((v_lit - 0.60) / 0.36, 0.0, 1.0));
	col *= v_lit * dir_tint;
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(0.96)), fog_color, v_fog);
}
