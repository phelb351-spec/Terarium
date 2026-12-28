shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.4 PASS 2 — PRINTS 1-5 PAINTERLY TERRAIN SHADER (60 FPS MOBILE!)
// - ONLY 2 texture taps on grass (dual-channel macro_wash + domain-warped grass_albedo)
// - Natural velvety Prints 1, 3, 4 meadow green (balanced exposure, ZERO neon!)
// - Lower cliffs show hand-painted rock_albedo; towering alpine peaks transition 100%
//   into clean Print 2 & Print 4 sculpted planar granite facets (ZERO brick tiling / ZERO white blowout!)
// =========================================================================

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_cool_tint : source_color = vec3(0.68, 0.82, 0.72);
uniform vec3 meadow_warm_tint : source_color = vec3(1.06, 1.02, 0.74);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;
varying float v_rock_mask;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	v_rock_mask = clamp(smoothstep(0.20, 0.38, slope) + COLOR.g, 0.0, 1.0);
}

void fragment() {
	vec2 wash_rg = texture(macro_wash, v_world_pos.xz * 0.0095).rg;
	float meadow_t = smoothstep(0.20, 0.80, wash_rg.r * 0.68 + wash_rg.g * 0.32);

	// 1 SINGLE anti-tiled hand-painted grass fetch with smooth organic warp
	vec2 grass_uv = v_world_pos.xz * 0.115 + (wash_rg - 0.5) * 0.65;
	vec3 grass_tex = texture(grass_albedo, grass_uv).rgb;
	vec3 grass_base = mix(vec3(0.28, 0.53, 0.21), grass_tex * vec3(0.80, 0.84, 0.82), 0.50);
	vec3 grass = grass_base * mix(meadow_cool_tint, meadow_warm_tint, meadow_t);

	vec3 col = grass;

	// Warm sandy shoreline & damp water edge
	float sand_t = clamp(v_color.r, 0.0, 1.0);
	if (sand_t > 0.01) {
		float wet_t = clamp(v_color.b, 0.0, 1.0);
		vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.09).rgb;
		sand *= mix(vec3(0.90, 0.84, 0.72), vec3(0.60, 0.52, 0.41), wet_t);
		col = mix(col, sand, sand_t);
	}

	// Lower cliffs use user's rock_albedo; towering alpine mountains become clean Print 2 & 4 sculpted granite!
	float rock_t = v_rock_mask;
	if (rock_t > 0.01) {
		float peak_t = smoothstep(26.0, 62.0, v_world_pos.y);

		vec3 rock;
		if (peak_t < 0.98) {
			vec3 wn = abs(v_world_normal);
			vec2 rock_uv = (wn.x > wn.z) ? v_world_pos.zy * 0.040 : v_world_pos.xy * 0.040;
			vec3 rock_tex = texture(rock_albedo, rock_uv).rgb * vec3(0.68, 0.72, 0.78);
			// Print 2 & 4 sculpted cool alpine granite (medium value so sunlight NEVER blows out to white!)
			vec3 alpine_granite = mix(vec3(0.44, 0.50, 0.60), vec3(0.58, 0.63, 0.70), wash_rg.r);
			rock = mix(rock_tex, alpine_granite, peak_t);
		} else {
			rock = mix(vec3(0.44, 0.50, 0.60), vec3(0.58, 0.63, 0.70), wash_rg.r);
		}

		col = mix(col, rock, rock_t);

		// Soft grass ledges on flat shoulders below high peaks (Print 2!)
		if (v_world_normal.y > 0.76 && v_world_pos.y > 4.0 && v_world_pos.y < 52.0) {
			col = mix(col, grass, 0.74);
		}

		// Crisp sculpted planar rock facets (Print 2 & 4 anime mountain planes!)
		vec3 flat_n = normalize(cross(dFdy(v_world_pos), dFdx(v_world_pos)));
		vec3 blended_wn = normalize(mix(v_world_normal, flat_n, rock_t * (0.50 + peak_t * 0.42)));
		NORMAL = normalize((VIEW_MATRIX * vec4(blended_wn, 0.0)).xyz);
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.98;
}

void light() {
	// Balanced high-contrast Studio Ghibli cel-lighting (warm sunlit planes vs rich slate-blue shadows!)
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float band1 = smoothstep(-0.06, 0.16, ndl);
	float band2 = smoothstep(0.32, 0.64, ndl);
	float lit = 0.30 + band1 * 0.46 + band2 * 0.24;
	vec3 tint = mix(vec3(0.52, 0.67, 0.96), vec3(1.04, 0.99, 0.89), smoothstep(0.34, 0.86, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.66;
}
