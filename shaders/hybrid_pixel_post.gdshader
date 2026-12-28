shader_type canvas_item;

// Subtle hybrid post-process for the SubViewport:
// mode 0 = Hybrid (crisp low-res retro-3D feel + slight warm vibrance, Prints 1-5 + 21-24)
// mode 1 = Full Pixel 3D (chunkier pixels + Bayer dithered color quantization, Prints 6-20)
// mode 2 = Clean Stylized (pure Prints 1-5)
uniform int style_mode = 0;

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

void fragment() {
	vec2 tex_size = vec2(textureSize(TEXTURE, 0));
	vec2 uv = UV;
	if (style_mode == 1) {
		// Chunky pixel-art grid snap
		vec2 grid = max(tex_size * 0.55, vec2(160.0, 90.0));
		uv = (floor(UV * grid) + 0.5) / grid;
	}
	vec4 c = texture(TEXTURE, uv);
	vec3 col = c.rgb;

	if (style_mode == 0) {
		// Hybrid: vibrant clean colors with very subtle crisp tonal punch
		float b = (bayer4x4(UV * tex_size) - 0.5) / 28.0;
		col = clamp(floor((col + b) * 24.0 + 0.5) / 24.0, 0.0, 1.0);
	} else if (style_mode == 1) {
		// Strong retro pixel-art palette + Bayer dither
		float b = (bayer4x4(UV * tex_size * 0.55) - 0.5) / 7.5;
		col = clamp(floor((col + b) * 8.0 + 0.5) / 8.0, 0.0, 1.0);
	}

	COLOR = vec4(col, c.a);
}
