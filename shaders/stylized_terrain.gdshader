shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.7 — SUNLIT GHIBLI MEADOW + MOVING CLOUD SHADOWS (60 FPS!)
// - Dramatic warm lime-green sunlight vs cool teal cloud shadows (Prints 1-5!)
// - ZERO shadow map pass / ZERO DirectionalLight3D (keeps locked 60 FPS!)
// - Soft slate-blue alpine spires w/ crisp directional facet contrast!
// =========================================================================

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

// Exact Print 1, 3, 4, 5 meadow palette: warm sunlit lime -> fresh spring -> cool shade!
uniform vec3 meadow_sun : source_color = vec3(0.56, 0.80, 0.25);
uniform vec3 meadow_mid : source_color = vec3(0.32, 0.68, 0.25);
uniform vec3 meadow_cool : source_color = vec3(0.18, 0.49, 0.28);
uniform vec3 fog_color : source_color = vec3(0.46, 0.74, 0.96);

const vec3 SUN_DIR = vec3(0.54, 0.66, 0.52);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;
varying float v_rock_mask;
varying float v_peak_t;
varying float v_fog;
varying float v_lit;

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
	float band = smoothstep(-0.18, 0.26, ndl);
	v_lit = mix(0.56, 1.05, band);
}

void fragment() {
	vec2 wash_rg = texture(macro_wash, v_world_pos.xz * 0.0085).rg;
	float meadow_t = smoothstep(0.16, 0.84, wash_rg.r * 0.68 + wash_rg.g * 0.32);

	// Soft painterly grass texture (user's grass_albedo.jpg)
	vec2 grass_uv = v_world_pos.xz * 0.12 + (wash_rg - 0.5) * 0.50;
	vec3 grass_tex = texture(grass_albedo, grass_uv).rgb;

	// Sweeping Ghibli cloud shadows (~75% sunlit golden valley, ~25% cool shadow pools!)
	vec2 c_uv = v_world_pos.xz * 0.0055 + vec2(TIME * 0.008, TIME * 0.004);
	float cloud_n = texture(macro_wash, c_uv).r * 0.65 + texture(macro_wash, c_uv * 2.1 + vec2(0.31, 0.17)).g * 0.35;
	float cloud_lit = smoothstep(0.18, 0.46, cloud_n);

	// Sweeping sunlit wind wave shimmer
	float wind_w = sin(TIME * 1.65 + v_world_pos.x * 0.09 + v_world_pos.z * 0.07) * 0.5 + 0.5;
	float wind_band = smoothstep(0.58, 0.96, wind_w) * 0.10;

	vec3 grass_pal = mix(meadow_cool, meadow_mid, clamp(meadow_t * 1.5, 0.0, 1.0));
	grass_pal = mix(grass_pal, meadow_sun, clamp((meadow_t - 0.38) * 1.6, 0.0, 1.0));
	vec3 grass = mix(grass_pal, grass_tex * vec3(0.84, 0.88, 0.72), 0.44);
	grass = mix(grass, meadow_sun * 1.06, wind_band * cloud_lit);

	// Rich cool teal cloud shadow wash vs warm golden sunlight!
	vec3 c_tint = mix(vec3(0.68, 0.82, 0.96), vec3(1.06, 1.02, 0.90), cloud_lit);
	grass *= mix(0.80, 1.06, cloud_lit) * c_tint;

	vec3 col = grass;

	float sand_t = clamp(v_color.r, 0.0, 1.0);
	if (sand_t > 0.01) {
		float wet_t = clamp(v_color.b, 0.0, 1.0);
		vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.08).rgb;
		sand *= mix(vec3(0.92, 0.84, 0.68), vec3(0.56, 0.49, 0.38), wet_t);
		sand *= mix(0.80, 1.02, cloud_lit) * c_tint;
		col = mix(col, sand, sand_t);
	}

	float rock_t = v_rock_mask;
	if (rock_t > 0.01) {
		vec3 wn = abs(v_world_normal);
		vec2 rock_uv = (wn.x > wn.z) ? v_world_pos.zy * 0.036 : v_world_pos.xy * 0.036;
		vec3 rock_tex = texture(rock_albedo, rock_uv).rgb;
		vec3 cliff_col = mix(rock_tex * vec3(0.74, 0.76, 0.82), vec3(0.46, 0.50, 0.58), 0.36);
		// Print 2 & 4 sculpted cool slate-blue mountain planes
		vec3 alpine_slate = mix(vec3(0.40, 0.46, 0.56), vec3(0.62, 0.66, 0.72), wash_rg.r * 0.5 + 0.25);
		vec3 rock = mix(cliff_col, alpine_slate, v_peak_t);
		col = mix(col, rock, rock_t);

		float ledge = smoothstep(0.74, 0.88, v_world_normal.y) * (1.0 - smoothstep(32.0, 62.0, v_world_pos.y));
		col = mix(col, grass, ledge * 0.82);
	}

	// Stronger sunlit warm vs cool slate-blue directional lighting!
	vec3 dir_tint = mix(vec3(0.64, 0.76, 0.96), vec3(1.05, 1.01, 0.89), clamp((v_lit - 0.56) / 0.49, 0.0, 1.0));
	col *= v_lit * dir_tint;
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(1.0)), fog_color, v_fog);
}
