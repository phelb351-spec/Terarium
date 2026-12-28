shader_type sky;

// ULTRA-FAST MOBILE GHIBLI SKY (Prints 1-5!)
// Uses pre-baked seamless clouds_tile.png (2 texture lookups instead of 10-octave GPU fBm!)

uniform sampler2D clouds_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith_color : source_color = vec3(0.24, 0.57, 0.93);
uniform vec3 mid_sky_color : source_color = vec3(0.42, 0.72, 0.96);
uniform vec3 horizon_color : source_color = vec3(0.73, 0.90, 0.99);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.86);
uniform vec3 cloud_lit_color : source_color = vec3(0.99, 0.995, 1.0);
uniform vec3 cloud_shadow_color : source_color = vec3(0.68, 0.81, 0.96);
uniform float cloud_speed = 0.0025;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	vec3 col = mix(horizon_color, mid_sky_color, smoothstep(0.0, 0.28, up));
	col = mix(col, zenith_color, smoothstep(0.22, 0.85, up));

	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	col += sun_color * (pow(sun_dot, 18.0) * 0.22 + pow(sun_dot, 4.0) * 0.07);
	col = mix(col, sun_color, smoothstep(0.9982, 0.9992, sun_dot));

	if (dir.y > 0.03) {
		vec2 uv = dir.xz / (dir.y + 0.24) * 0.095;
		vec2 drift = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);

		float n1 = texture(clouds_tex, uv + drift).r;
		float n2 = texture(clouds_tex, uv * 2.25 - drift * 0.6 + vec2(0.37, 0.61)).r;
		float d = n1 * 0.72 + n2 * 0.28;

		float horizon_fade = smoothstep(0.03, 0.15, dir.y) * (1.0 - smoothstep(0.76, 0.98, dir.y) * 0.35);
		float mask = smoothstep(0.455, 0.495, d) * horizon_fade;

		// Cheap 1-tap directional cloud shading (sunlit top vs cool painterly blue underside!)
		float lit_n = texture(clouds_tex, uv - sun_dir.xz * 0.018 + drift).r;
		float shade = smoothstep(-0.05, 0.08, (lit_n - n1) + 0.03);
		vec3 cloud_col = mix(cloud_shadow_color, cloud_lit_color, shade);

		col = mix(col, cloud_col, mask * 0.95);
	}

	COLOR = col;
}
