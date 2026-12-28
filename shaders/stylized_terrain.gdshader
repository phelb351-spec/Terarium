shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.5 PASS 2 — NATURAL PAINTERLY GHIBLI MEADOW (Prints 1-5!)
// - Balanced warm olive-emerald spring green (ZERO neon / ZERO dark mud!)
// - Sweeping sunlit wind-wave shimmer baked right into the ground!
// - Crisp cool slate-grey alpine granite spires behind the valley!
// =========================================================================

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_sun : source_color = vec3(0.45, 0.71, 0.27);
uniform vec3 meadow_cool : source_color = vec3(0.22, 0.52, 0.24);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;
varying float v_rock_mask;
varying float v_peak_t;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	v_rock_mask = clamp(smoothstep(0.18, 0.36, slope) + COLOR.g, 0.0, 1.0);
	v_peak_t = smoothstep(24.0, 52.0, v_world_pos.y);
}

void fragment() {
	vec2 wash_rg = texture(macro_wash, v_world_pos.xz * 0.0085).rg;
	float meadow_t = smoothstep(0.18, 0.82, wash_rg.r * 0.65 + wash_rg.g * 0.35);

	vec2 grass_uv = v_world_pos.xz * 0.105 + (wash_rg - 0.5) * 0.55;
	vec3 grass_tex = texture(grass_albedo, grass_uv).rgb;

	float wind_w = sin(TIME * 1.65 + v_world_pos.x * 0.085 + v_world_pos.z * 0.068) * 0.5 + 0.5;
	float wind_band = smoothstep(0.56, 0.96, wind_w) * 0.12;

	vec3 grass_palette = mix(meadow_cool, meadow_sun, meadow_t);
	vec3 grass = mix(grass_palette, grass_tex * vec3(0.76, 0.80, 0.72), 0.50);
	grass = mix(grass, meadow_sun * 1.04, wind_band);

	vec3 col = grass;

	float sand_t = clamp(v_color.r, 0.0, 1.0);
	if (sand_t > 0.01) {
		float wet_t = clamp(v_color.b, 0.0, 1.0);
		vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.08).rgb;
		sand *= mix(vec3(0.84, 0.77, 0.64), vec3(0.56, 0.49, 0.38), wet_t);
		col = mix(col, sand, sand_t);
	}

	float rock_t = v_rock_mask;
	if (rock_t > 0.01) {
		vec3 wn = abs(v_world_normal);
		vec2 rock_uv = (wn.x > wn.z) ? v_world_pos.zy * 0.036 : v_world_pos.xy * 0.036;
		vec3 rock_tex = texture(rock_albedo, rock_uv).rgb;
		vec3 cliff_col = mix(rock_tex * vec3(0.68, 0.71, 0.77), vec3(0.42, 0.46, 0.52), 0.35);
		vec3 alpine_slate = mix(vec3(0.36, 0.42, 0.50), vec3(0.52, 0.56, 0.63), wash_rg.r * 0.6 + 0.2);
		vec3 rock = mix(cliff_col, alpine_slate, v_peak_t);
		col = mix(col, rock, rock_t);

		float ledge = smoothstep(0.74, 0.88, v_world_normal.y) * (1.0 - smoothstep(32.0, 62.0, v_world_pos.y));
		col = mix(col, grass, ledge * 0.80);

		vec3 flat_n = normalize(cross(dFdy(v_world_pos), dFdx(v_world_pos)));
		vec3 blended_wn = normalize(mix(v_world_normal, flat_n, rock_t * (0.40 + v_peak_t * 0.50)));
		NORMAL = normalize((VIEW_MATRIX * vec4(blended_wn, 0.0)).xyz);
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float band = smoothstep(-0.14, 0.28, ndl);
	float hi = smoothstep(0.38, 0.78, ndl);
	float lit = mix(0.46, 0.84, band) + hi * 0.12;
	vec3 tint = mix(vec3(0.62, 0.74, 0.94), vec3(1.03, 0.99, 0.90), band);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.68;
}
