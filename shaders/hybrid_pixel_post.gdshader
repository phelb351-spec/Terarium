shader_type canvas_item;

// Subtle 13% stylized touch over the full-res Prints 1-5 world:
// mode 0 = Padrao (87% Prints 1-5 limpo + 13% toque estilizado sutil)
// mode 1 = Pixel 3D (modo retro opcional com dithering mais forte)
// mode 2 = Puro 3D (100% suave)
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
		vec2 grid = max(tex_size * 0.32, vec2(240.0, 135.0));
		uv = (floor(UV * grid) + 0.5) / grid;
	}
	vec4 c = texture(TEXTURE, uv);
	vec3 col = c.rgb;

	if (style_mode == 0) {
		// Ultra-subtle ~13% stylized tonal crispness (keeps Prints 1-5 smooth & lush!)
		float b = (bayer4x4(UV * tex_size * 0.5) - 0.5) / 56.0;
		col = clamp(col + b, 0.0, 1.0);
	} else if (style_mode == 1) {
		float b = (bayer4x4(UV * tex_size * 0.32) - 0.5) / 9.0;
		col = clamp(floor((col + b) * 9.0 + 0.5) / 9.0, 0.0, 1.0);
	}

	COLOR = vec4(col, c.a);
}
