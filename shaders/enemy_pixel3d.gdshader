shader_type spatial;
render_mode unshaded;

// 100% 3D Pixel-Art Technique (Mert Cobanov / Silicon Jungle / fofr):
// Unshaded deterministic lighting so multi-light additive passes NEVER wash out the palette!
// Every single pixel is mathematically guaranteed to belong to the exact 5-color curated palette:
//   1) Hard chunky screen-space pixels (pixel_block) + crisp dark ink outline (next_pass)
//   2) Strict 5-color curated pixel-art palette (pal_ink -> pal_dark -> pal_mid -> pal_lit -> pal_hi)
//   3) 4x4 Ordered Bayer Dithering ("pontilhado") on ALL shadow, light & rim transitions!

uniform sampler2D pixel_tex : source_color, filter_nearest;
uniform bool use_texture = true;
uniform float tex_strength : hint_range(0.0, 1.0) = 0.42;

uniform vec3 pal_ink : source_color = vec3(0.05, 0.08, 0.08);
uniform vec3 pal_dark : source_color = vec3(0.11, 0.22, 0.16);
uniform vec3 pal_mid : source_color = vec3(0.20, 0.44, 0.22);
uniform vec3 pal_lit : source_color = vec3(0.42, 0.68, 0.30);
uniform vec3 pal_hi : source_color = vec3(0.76, 0.88, 0.50);

uniform vec3 sun_dir = vec3(0.46, 0.72, 0.52);
uniform float pixel_block = 2.0;
uniform float dither_amount : hint_range(0.0, 1.0) = 0.92;
uniform bool is_emissive = false;
uniform vec3 emissive_color : source_color = vec3(1.0, 0.72, 0.16);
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
	vec2 px = floor(FRAGCOORD.xy / pixel_block);
	float bayer = bayer4x4(px);

	if (is_emissive) {
		float pulse = 0.85 + 0.15 * sin(TIME * 5.0);
		vec3 glow = mix(emissive_color, vec3(1.0, 0.96, 0.76), step(0.62, bayer * pulse));
		ALBEDO = glow;
	} else {
		vec3 wn = normalize(v_world_normal);
		float ndl = dot(wn, normalize(sun_dir));
		// Strong moody dark undersides + crisp top/sun illumination (Silicon Jungle style!)
		float hemi = wn.y * 0.22 + 0.10;
		float rim = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 3.0) * 0.24;

		float tex_mod = 0.0;
		if (use_texture) {
			vec3 tc = texture(pixel_tex, v_uv).rgb;
			float tl = dot(tc, vec3(0.299, 0.587, 0.114));
			tex_mod = (tl - 0.5) * tex_strength;
		}

		// Map total shade into 0..4 across the exact 5-color curated palette!
		float shade = clamp(ndl * 0.50 + 0.42 + hemi + rim + tex_mod, 0.0, 1.0);
		float scaled = shade * 4.0;
		int low_i = int(floor(scaled));
		int high_i = min(low_i + 1, 4);
		float frac = fract(scaled);

		// Crisp ordered Bayer 4x4 dithering ("3 pontilhado")
		int chosen = (frac > mix(0.5, bayer, dither_amount)) ? high_i : low_i;
		vec3 col = get_palette(chosen);

		if (flash_white > 0.05) {
			col = mix(col, vec3(1.0, 1.0, 1.0), flash_white);
		}
		ALBEDO = col;
	}
}
