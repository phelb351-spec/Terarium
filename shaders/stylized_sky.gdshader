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

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	vec3 col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.25, up));
	col = mix(col, zenith_color, smoothstep(0.18, 0.78, up));

	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);

	// Soft golden atmospheric scattering around sun + crisp sunlit disc
	float wide_glow = pow(sun_dot, 5.0) * 0.16 * (1.0 - up * 0.45);
	float tight_glow = pow(sun_dot, 36.0) * 0.34;
	col += sun_halo_color * (wide_glow + tight_glow);
	col = mix(col, sun_color, smoothstep(0.9972, 0.9990, sun_dot));

	COLOR = clamp(col, vec3(0.0), vec3(1.0));
}
