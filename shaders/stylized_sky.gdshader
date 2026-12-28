shader_type sky;

// =========================================================================
// TERARIUM v0.4 — CLEAN CRISP PRINTS 1-5 AZURE SKY DOME (ZERO GPU LOOPS!)
// - Pure smooth Studio Ghibli cerulean zenith -> soft luminous horizon!
// - Crisp billowing 3D cumulus clouds are rendered via dedicated Ghibli cloud sprites!
// =========================================================================

uniform vec3 zenith_color : source_color = vec3(0.22, 0.54, 0.92);
uniform vec3 mid_sky_color : source_color = vec3(0.39, 0.69, 0.96);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.87, 0.99);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.86);

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	vec3 col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.26, up));
	col = mix(col, zenith_color, smoothstep(0.20, 0.82, up));

	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	col += sun_color * (pow(sun_dot, 22.0) * 0.20 + pow(sun_dot, 4.0) * 0.06);
	col = mix(col, sun_color, smoothstep(0.9980, 0.9992, sun_dot));

	COLOR = col;
}
