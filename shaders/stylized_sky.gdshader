shader_type sky;

// =========================================================================
// TERARIUM v0.9 — LUMINOUS GHIBLI / HYTALE SUNLIT SKY DOME
// - Crisp cerulean zenith -> luminous warm pastel sky horizon
// - Glowing golden afternoon sun disc + soft atmospheric sun-scatter halo!
// =========================================================================

uniform vec3 zenith_color : source_color = vec3(0.20, 0.54, 0.94);
uniform vec3 mid_sky_color : source_color = vec3(0.40, 0.72, 0.98);
uniform vec3 horizon_color : source_color = vec3(0.76, 0.91, 1.00);
uniform vec3 sun_color : source_color = vec3(1.00, 0.96, 0.80);
uniform vec3 sun_halo_color : source_color = vec3(1.00, 0.93, 0.74);
uniform vec3 cloud_color : source_color = vec3(1.00, 0.99, 0.96);
uniform float day_factor : hint_range(0.0, 1.0) = 1.0;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);
	float below = clamp(-dir.y, 0.0, 1.0);

	vec3 col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.28, up));
	col = mix(col, zenith_color, smoothstep(0.18, 0.80, up));
	col = mix(col, horizon_color * 0.62, smoothstep(0.0, 0.35, below));

	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);

	// Soft golden atmospheric scattering around sun (subtler silver glow at night)
	float halo_scale = mix(0.22, 1.0, day_factor);
	float wide_glow = pow(sun_dot, 5.0) * 0.18 * (1.0 - up * 0.40) * halo_scale;
	float tight_glow = pow(sun_dot, 36.0) * 0.36 * halo_scale;
	col += sun_halo_color * (wide_glow + tight_glow);
	col = mix(col, sun_color, smoothstep(0.9972, 0.9990, sun_dot) * day_factor);

	// Stylized drifting Hytale/Ghibli sky cloud wisps (analytic, zero texture fetch!)
	if (dir.y > 0.04) {
		vec2 cuv = dir.xz / (dir.y + 0.28) * 1.35 + vec2(TIME * 0.012, TIME * 0.005);
		float n1 = sin(cuv.x * 1.7 + sin(cuv.y * 1.3) * 1.1) * cos(cuv.y * 1.5 - cos(cuv.x * 1.2) * 0.9);
		float n2 = sin(cuv.x * 3.4 - cuv.y * 2.1 + 1.4) * 0.38;
		float cmask = smoothstep(0.26, 0.68, n1 + n2) * smoothstep(0.04, 0.24, dir.y) * (1.0 - smoothstep(0.75, 0.98, dir.y));
		vec3 lit_cloud = mix(cloud_color * 0.88, cloud_color + sun_halo_color * 0.16 * pow(sun_dot, 2.0), day_factor);
		col = mix(col, lit_cloud, cmask * mix(0.18, 0.56, day_factor));
	}

	COLOR = clamp(col, vec3(0.0), vec3(1.0));
}
