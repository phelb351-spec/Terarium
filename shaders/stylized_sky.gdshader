shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.24, 0.56, 0.92);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.84, 0.98);
uniform vec3 ground_color : source_color = vec3(0.32, 0.55, 0.42);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.84);
uniform vec3 cloud_lit_color : source_color = vec3(0.98, 0.99, 1.0);
uniform vec3 cloud_shadow_color : source_color = vec3(0.68, 0.81, 0.96);
uniform float cloud_speed = 0.008;
uniform float cloud_coverage = 0.48;
uniform float pixel_steps = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 m = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = m * p * 2.03 + vec2(17.1, 31.7);
		a *= 0.48;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	// Bright Ghibli sky gradient
	float sky_t = pow(up, 0.52);
	vec3 col = mix(horizon_color, zenith_color, sky_t);

	// Soft horizon warm glow
	float horizon_band = exp(-abs(dir.y) * 9.0);
	col = mix(col, vec3(0.76, 0.90, 0.99), horizon_band * 0.45);

	// Sun disc & soft halo
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float sun_disc = smoothstep(0.9975, 0.9988, sun_dot);
	float sun_halo = pow(sun_dot, 22.0) * 0.35 + pow(sun_dot, 5.0) * 0.12;
	col += sun_color * sun_halo;
	col = mix(col, sun_color, sun_disc);

	// Painted fluffy cumulus clouds (Prints 1, 2, 4, 5 style)
	if (dir.y > 0.035) {
		vec2 uv = dir.xz / (dir.y + 0.18);
		if (pixel_steps > 1.0) {
			uv = floor(uv * pixel_steps) / pixel_steps;
		}
		vec2 t_offset = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);

		// Main billowing shapes + puff detail
		float base_n = fbm(uv * 0.55 + t_offset);
		float puff_n = fbm(uv * 1.45 - t_offset * 0.6 + vec2(5.2, 2.7));
		float density = base_n * 0.72 + puff_n * 0.28;

		// Horizon fade so clouds sit naturally above the mountains
		float fade = smoothstep(0.035, 0.22, dir.y) * (1.0 - smoothstep(0.72, 0.98, dir.y) * 0.35);

		// Crisp stylized cloud silhouette with soft painted edge
		float cloud_mask = smoothstep(cloud_coverage, cloud_coverage + 0.09, density) * fade;

		// Stylized 2-tone cel lighting on clouds (sunlit top vs cool underside)
		vec2 sun_uv = uv - sun_dir.xz * 0.12;
		float lit_sample = fbm(sun_uv * 0.55 + t_offset) * 0.72 + puff_n * 0.28;
		float shade = smoothstep(-0.04, 0.08, lit_sample - density + 0.035);
		// Stepped painterly shading
		shade = floor(shade * 3.0 + 0.5) / 3.0;
		vec3 cloud_col = mix(cloud_shadow_color, cloud_lit_color, shade);

		col = mix(col, cloud_col, cloud_mask * 0.94);
	} else if (dir.y < 0.0) {
		col = mix(horizon_color * 0.85, ground_color, clamp(-dir.y * 4.0, 0.0, 1.0));
	}

	COLOR = col;
}
