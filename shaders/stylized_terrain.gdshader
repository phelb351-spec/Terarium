shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.6 — ULTRA-FAST UNSHADED GHIBLI TERRAIN (60 FPS ANDROID!)
// - ZERO DirectionalLight3D / ZERO shadow-map PCF / ZERO engine fog!
// - Hardcoded sun direction + inline 1-instruction vertex horizon haze
// - Warm natural Ghibli meadow matching user's drawing reference 1:1
// =========================================================================

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_sun : source_color = vec3(0.47, 0.74, 0.28);
uniform vec3 meadow_cool : source_color = vec3(0.24, 0.54, 0.24);
uniform vec3 fog_color : source_color = vec3(0.44, 0.72, 0.96);

const vec3 SUN_DIR = vec3(0.50, 0.72, 0.48);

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
	v_rock_mask = clamp(smoothstep(0.18, 0.36, slope) + COLOR.g, 0.0, 1.0);
	v_peak_t = smoothstep(24.0, 52.0, v_world_pos.y);

	float cam_d = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 180.0) / 290.0, 0.0, 0.72);

	// Per-vertex cel lighting = HUGE mobile fragment speedup!
	float ndl = dot(v_world_normal, normalize(SUN_DIR));
	float band = smoothstep(-0.12, 0.30, ndl);
	v_lit = mix(0.64, 1.00, band);
}

void fragment() {
	vec2 wash_rg = texture(macro_wash, v_world_pos.xz * 0.0085).rg;
	float meadow_t = smoothstep(0.18, 0.82, wash_rg.r * 0.65 + wash_rg.g * 0.35);

	vec2 grass_uv = v_world_pos.xz * 0.11 + (wash_rg - 0.5) * 0.55;
	vec3 grass_tex = texture(grass_albedo, grass_uv).rgb;

	float wind_w = sin(TIME * 1.65 + v_world_pos.x * 0.085 + v_world_pos.z * 0.068) * 0.5 + 0.5;
	float wind_band = smoothstep(0.56, 0.96, wind_w) * 0.11;

	vec3 grass_palette = mix(meadow_cool, meadow_sun, meadow_t);
	vec3 grass = mix(grass_palette, grass_tex * vec3(0.76, 0.80, 0.72), 0.50);
	grass = mix(grass, meadow_sun * 1.05, wind_band);

	vec3 col = grass;

	float sand_t = clamp(v_color.r, 0.0, 1.0);
	if (sand_t > 0.01) {
		float wet_t = clamp(v_color.b, 0.0, 1.0);
		vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.08).rgb;
		sand *= mix(vec3(0.86, 0.78, 0.64), vec3(0.58, 0.50, 0.39), wet_t);
		col = mix(col, sand, sand_t);
	}

	float rock_t = v_rock_mask;
	if (rock_t > 0.01) {
		vec3 wn = abs(v_world_normal);
		vec2 rock_uv = (wn.x > wn.z) ? v_world_pos.zy * 0.036 : v_world_pos.xy * 0.036;
		vec3 rock_tex = texture(rock_albedo, rock_uv).rgb;
		vec3 cliff_col = mix(rock_tex * vec3(0.70, 0.73, 0.79), vec3(0.44, 0.48, 0.54), 0.35);
		vec3 alpine_slate = mix(vec3(0.38, 0.44, 0.52), vec3(0.56, 0.60, 0.67), wash_rg.r * 0.6 + 0.2);
		vec3 rock = mix(cliff_col, alpine_slate, v_peak_t);
		col = mix(col, rock, rock_t);

		float ledge = smoothstep(0.74, 0.88, v_world_normal.y) * (1.0 - smoothstep(32.0, 62.0, v_world_pos.y));
		col = mix(col, grass, ledge * 0.80);
	}

	vec3 tint = mix(vec3(0.76, 0.85, 0.98), vec3(1.03, 1.00, 0.92), clamp((v_lit - 0.64) / 0.36, 0.0, 1.0));
	col *= v_lit * tint;
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(1.0)), fog_color, v_fog);
}
