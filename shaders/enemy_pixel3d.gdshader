shader_type spatial;
render_mode unshaded, fog_disabled;

// 100% 3D Pixel-Art Technique rendered inside the dedicated 320x180 EnemyPixelViewport!
// Because the viewport itself rasterizes at true chunky pixel-art resolution (320x180),
// pixel_block = 1.0 produces razor-sharp 1:1 authentic pixel-art dithering,
// strict 5-tone curated Silicon Jungle palettes, and real organic 3D rotation!

uniform sampler2D pixel_tex : source_color, filter_nearest;
uniform bool use_texture = false;
uniform float tex_strength : hint_range(0.0, 1.0) = 0.28;

uniform vec3 pal_ink : source_color = vec3(0.04, 0.08, 0.07);
uniform vec3 pal_dark : source_color = vec3(0.09, 0.22, 0.14);
uniform vec3 pal_mid : source_color = vec3(0.18, 0.44, 0.21);
uniform vec3 pal_lit : source_color = vec3(0.38, 0.66, 0.28);
uniform vec3 pal_hi : source_color = vec3(0.72, 0.88, 0.48);

uniform vec3 sun_dir = vec3(0.45, 0.72, 0.52);
uniform float dither_amount : hint_range(0.0, 1.0) = 0.94;
uniform bool is_emissive = false;
uniform vec3 emissive_color : source_color = vec3(1.0, 0.70, 0.16);
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_normal;
varying vec2 v_uv;

float bayer4x4(vec2 p) {
	int x = int(mod(floor(p.x), 4.0));
	int y = int(mod(floor(p.y), 4.0));
	int idx = y * 4 + x;
	const float m[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx];
}

vec3 get_palette(int idx) {
	if (idx <= 0) return pal_ink;
	if (idx == 1) return pal_dark;
	if (idx == 2) return pal_mid;
	if (idx == 3) return pal_lit;
	return pal_hi;
}

void vertex() {
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_uv = UV;
}

void fragment() {
	float bayer = bayer4x4(FRAGCOORD.xy);

	if (is_emissive) {
		float pulse = 0.85 + 0.15 * sin(TIME * 5.0);
		ALBEDO = mix(emissive_color, vec3(1.0, 0.96, 0.78), step(0.60, bayer * pulse));
	} else {
		vec3 wn = normalize(v_world_normal);
		float ndl = dot(wn, normalize(sun_dir));
		// Moody Silicon Jungle dramatic shading (deep shadows + crisp bright rim!)
		float hemi = wn.y * 0.20 + 0.06;
		float rim = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 2.8) * 0.26;

		float tex_mod = 0.0;
		if (use_texture) {
			vec3 tc = texture(pixel_tex, v_uv).rgb;
			tex_mod = (dot(tc, vec3(0.299, 0.587, 0.114)) - 0.5) * tex_strength;
		}

		float shade = clamp(ndl * 0.52 + 0.38 + hemi + rim + tex_mod, 0.0, 1.0);
		float scaled = shade * 4.0;
		int low_i = int(floor(scaled));
		int high_i = min(low_i + 1, 4);
		float frac = fract(scaled);

		int chosen = (frac > mix(0.5, bayer, dither_amount)) ? high_i : low_i;
		vec3 col = get_palette(chosen);
		if (flash_white > 0.05) {
			col = mix(col, vec3(1.0, 1.0, 1.0), flash_white);
		}
		ALBEDO = col;
	}
}
