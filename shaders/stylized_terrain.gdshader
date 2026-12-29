shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.9 PASS 2 — TRUE REFERENCE PASTEL GREEN + 3/4 GOLDEN SUNLIGHT
// - 3/4 side-front golden sun (0.68, 0.62, 0.38) => warm lit cliffs, hero &
//   trees with crisp cool sky-blue shadow planes (EXACT Prints 1-5!)
// - Vibrant pastel green & light pastel green meadow calibrated to arg0wv!
// =========================================================================

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

// Calibrated vibrant pastel spring green & light pastel yellow-green (ZERO dark mud, ZERO grey chalk!)
uniform vec3 meadow_cool : source_color = vec3(0.35, 0.73, 0.27);
uniform vec3 meadow_mid : source_color = vec3(0.47, 0.83, 0.30);
uniform vec3 meadow_sun : source_color = vec3(0.67, 0.92, 0.37);
uniform vec3 fog_color : source_color = vec3(0.54, 0.80, 0.99);

// 3/4 Golden Afternoon Sun (shines from upper front-right so cliffs, peaks & hero are beautifully sculpted!)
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

	// Crisp sweeping golden sunlight & soft cool cloud-shadow pools (Print 5!)
	vec2 c_uv = v_world_pos.xz * 0.0046 + vec2(TIME * 0.006, TIME * 0.003);
	float cloud_n = texture(macro_wash, c_uv).r;
	v_cloud_lit = smoothstep(0.24, 0.56, cloud_n);
}

void fragment() {
	vec2 grass_uv = v_world_pos.xz * 0.13;
	vec3 grass_tex = texture(grass_albedo, grass_uv).rgb;

	float wind_w = sin(TIME * 1.65 + v_world_pos.x * 0.09 + v_world_pos.z * 0.07) * 0.5 + 0.5;
	float wind_band = smoothstep(0.54, 0.95, wind_w) * 0.18;

	vec3 grass_pal = mix(meadow_cool, meadow_mid, clamp(v_meadow_t * 1.45, 0.0, 1.0));
	grass_pal = mix(grass_pal, meadow_sun, clamp((v_meadow_t - 0.34) * 1.55, 0.0, 1.0));
	vec3 grass = mix(grass_pal, grass_tex * vec3(1.06, 1.10, 0.96), 0.20);
	grass = mix(grass, meadow_sun * 1.06, wind_band * v_cloud_lit);

	// Warm sunlit gold vs cool pastel sky shadow (readable sunlight!)
	vec3 cloud_tint = mix(vec3(0.80, 0.93, 1.00), vec3(1.06, 1.03, 0.88), v_cloud_lit);
	float grass_lit = mix(0.76, 1.05, smoothstep(-0.20, 0.42, v_sun_ndl));
	vec3 grass_dir_tint = mix(vec3(0.78, 0.90, 1.02), vec3(1.05, 1.02, 0.90), smoothstep(-0.14, 0.44, v_sun_ndl));
	vec3 col = grass * grass_lit * grass_dir_tint * mix(0.84, 1.03, v_cloud_lit) * cloud_tint;

	// Warm golden sandy riverbanks & coves
	float sand_t = clamp(v_color.r, 0.0, 1.0);
	if (sand_t > 0.01) {
		float wet_t = clamp(v_color.b, 0.0, 1.0);
		vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.09).rgb;
		sand = mix(sand * vec3(1.06, 0.96, 0.78), vec3(0.88, 0.80, 0.62), 0.35);
		sand *= mix(vec3(1.0), vec3(0.68, 0.62, 0.52), wet_t);
		sand *= mix(0.82, 1.05, smoothstep(-0.2, 0.4, v_sun_ndl)) * cloud_tint;
		col = mix(col, sand, sand_t);
	}

	// Luminous Print 2 & Print 4 sculpted rocky cliffs & sky-tinted alpine peaks!
	float rock_t = v_rock_mask;
	if (rock_t > 0.01) {
		vec3 wn = abs(v_world_normal);
		vec2 rock_uv = (wn.x > wn.z) ? v_world_pos.zy * 0.038 : v_world_pos.xy * 0.038;
		vec3 rock_tex = texture(rock_albedo, rock_uv).rgb;

		float strata = sin(v_world_pos.y * 0.90 + rock_tex.r * 3.2) * 0.5 + 0.5;
		vec3 cliff_base = mix(rock_tex * vec3(0.86, 0.90, 0.95), vec3(0.64, 0.69, 0.76), 0.42);
		cliff_base *= mix(0.90, 1.08, strata);
		vec3 alpine_slate = mix(vec3(0.56, 0.67, 0.80), vec3(0.76, 0.82, 0.89), v_meadow_t);
		vec3 rock = mix(cliff_base, alpine_slate, v_peak_t);

		// Crisp stylized 2-tone cel sun/shadow split on sculpted cliff faces!
		float rock_step = smoothstep(-0.08, 0.32, v_sun_ndl);
		float rock_shade = mix(0.62, 1.10, rock_step);
		vec3 rock_tint = mix(vec3(0.70, 0.84, 1.06), vec3(1.08, 1.03, 0.92), rock_step);
		rock *= rock_shade * rock_tint;

		col = mix(col, rock, rock_t);

		// Lush pastel green grass cap on flat rocky terrace ledges!
		float ledge = smoothstep(0.70, 0.84, v_world_normal.y) * (1.0 - smoothstep(42.0, 74.0, v_world_pos.y));
		col = mix(col, grass * grass_lit * cloud_tint, ledge * 0.92);
	}

	ALBEDO = mix(clamp(col, vec3(0.0), vec3(0.96)), fog_color, v_fog);
}
