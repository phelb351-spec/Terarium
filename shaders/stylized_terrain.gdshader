shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// PRO HAND-PAINTED INFINITE TERRAIN SHADER (v0.3 Polished!)
// - Anti-tiling dual-scale grass + rich natural Prints 1-4 emerald/sunlit watercolor wash
// - Monumental triplanar rock on cliffs + smooth slate-blue blend on colossal alpine peaks (ZERO tiling/stripes!)

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 grass_warm_tint : source_color = vec3(0.92, 0.96, 0.66);
uniform vec3 grass_cool_tint : source_color = vec3(0.58, 0.80, 0.60);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_color;

vec3 triplanar_rock(vec3 wp, vec3 wn, float scale) {
	vec3 w = abs(wn);
	w = pow(w, vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 cx = texture(rock_albedo, wp.zy * scale).rgb;
	vec3 cy = texture(rock_albedo, wp.xz * scale).rgb;
	vec3 cz = texture(rock_albedo, wp.xy * scale).rgb;
	return cx * w.x + cy * w.y + cz * w.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	float wash = texture(macro_wash, v_world_pos.xz * 0.0085).r;
	float wash_detail = texture(macro_wash, v_world_pos.xz * 0.026 + vec2(0.41, 0.23)).r;
	float meadow_t = smoothstep(0.25, 0.76, wash * 0.70 + wash_detail * 0.30);

	// Dual-scale anti-tiling hand-painted grass (rich Prints 1-4 greens, zero neon!)
	vec2 guv1 = v_world_pos.xz * 0.13;
	vec2 guv2 = vec2(v_world_pos.x * 0.038 + v_world_pos.z * 0.022, -v_world_pos.x * 0.022 + v_world_pos.z * 0.038);
	vec3 grass = mix(texture(grass_albedo, guv1).rgb, texture(grass_albedo, guv2).rgb, 0.44);
	grass *= mix(grass_cool_tint, grass_warm_tint, meadow_t);

	// Golden beach sand + wet rim
	float sand_t = clamp(v_color.r, 0.0, 1.0);
	float wet_t = clamp(v_color.b, 0.0, 1.0);
	vec3 sand = texture(sand_albedo, v_world_pos.xz * 0.10).rgb;
	sand *= mix(vec3(0.95, 0.92, 0.85), vec3(0.62, 0.56, 0.46), wet_t);

	// Monumental triplanar rock on cliffs + smooth painterly slate blend on giant alpine peaks!
	float slope = 1.0 - clamp(v_world_normal.y, 0.0, 1.0);
	float rock_t = clamp(smoothstep(0.22, 0.42, slope) + v_color.g, 0.0, 1.0);
	vec3 col = mix(grass, sand, sand_t);

	if (rock_t > 0.01) {
		vec3 rock_tex = triplanar_rock(v_world_pos, v_world_normal, 0.032) * vec3(0.76, 0.78, 0.84);
		// Blend cleanly into smooth painterly alpine slate on giant high mountains (Prints 1 & 2 — zero stripes!)
		vec3 alpine_slate = mix(vec3(0.42, 0.48, 0.58), vec3(0.58, 0.65, 0.76), wash);
		float peak_blend = smoothstep(34.0, 88.0, v_world_pos.y);
		vec3 rock = mix(rock_tex, alpine_slate, peak_blend * 0.68);
		col = mix(col, rock, rock_t);

		if (v_world_normal.y > 0.74 && v_world_pos.y > 4.0 && v_world_pos.y < 68.0) {
			col = mix(col, grass, 0.68);
		}
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float soft_cel = smoothstep(-0.14, 0.30, ndl) * 0.56 + smoothstep(0.32, 0.68, ndl) * 0.30 + 0.26;
	vec3 light_tint = mix(vec3(0.70, 0.82, 1.0), vec3(1.03, 1.00, 0.92), smoothstep(0.28, 0.88, soft_cel));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft_cel * light_tint * 0.52;
}
