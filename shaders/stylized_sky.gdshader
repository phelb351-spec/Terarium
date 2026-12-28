shader_type sky;

// Prints 1-5 Sky: luminous Ghibli cerulean zenith, soft pastel sky horizon,
// and big billowing painted cumulus clouds with crisp sunlit tops & cool blue undersides!

uniform vec3 zenith_color : source_color = vec3(0.24, 0.57, 0.93);
uniform vec3 mid_sky_color : source_color = vec3(0.42, 0.72, 0.96);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.89, 0.99);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.86);
uniform vec3 cloud_lit_color : source_color = vec3(0.99, 0.995, 1.0);
uniform vec3 cloud_mid_color : source_color = vec3(0.84, 0.91, 0.98);
uniform vec3 cloud_shadow_color : source_color = vec3(0.64, 0.78, 0.95);
uniform float cloud_speed = 0.005;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.54;
	mat2 m = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += a * noise2(p);
		p = m * p * 2.02 + vec2(17.1, 31.7);
		a *= 0.48;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	// Smooth Ghibli 3-stop sky gradient
	vec3 col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.28, up));
	col = mix(col, zenith_color, smoothstep(0.22, 0.85, up));

	// Warm sun disc + atmospheric scatter
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	col += sun_color * (pow(sun_dot, 18.0) * 0.25 + pow(sun_dot, 4.0) * 0.08);
	col = mix(col, sun_color, smoothstep(0.9982, 0.9992, sun_dot));

	// Big billowing Ghibli painted cumulus clouds (Prints 2, 4, 5!)
	if (dir.y > 0.03) {
		vec2 uv = dir.xz / (dir.y + 0.16);
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.3);

		float shape = fbm(uv * 0.42 + drift);
		float puffs = fbm(uv * 1.35 - drift * 0.5 + vec2(4.2, 8.1));
		float d = shape * 0.72 + puffs * 0.28;

		float horizon_fade = smoothstep(0.03, 0.16, dir.y) * (1.0 - smoothstep(0.75, 0.98, dir.y) * 0.35);
		// Crisp painted Ghibli cumulus edge (Prints 2 & 4!)
		float mask = smoothstep(0.505, 0.528, d) * horizon_fade;

		// Sunlit top vs cool painterly blue underside
		float lit_d = fbm((uv - sun_dir.xz * 0.14) * 0.42 + drift) * 0.72 + puffs * 0.28;
		float shade = smoothstep(-0.05, 0.09, (lit_d - d) + 0.035);
		vec3 cloud_col = mix(cloud_shadow_color, cloud_mid_color, smoothstep(0.15, 0.55, shade));
		cloud_col = mix(cloud_col, cloud_lit_color, smoothstep(0.50, 0.85, shade));

		col = mix(col, cloud_col, mask * 0.96);
	}

	COLOR = col;
}
