shader_type canvas_item;

// Composites the 320x180 EnemyPixelViewport over the full-resolution Ghibli world!
// 1) Discards transparent pixels & Layer-3 magenta (#FF00FF) terrain depth occluders
// 2) Draws a razor-sharp 1-pixel dark ink pixel-art outline around EVERY enemy silhouette
//    directly on the 320x180 chunky pixel grid (EXACT Prints 11, 25, 26 look!)

uniform vec4 outline_color : source_color = vec4(0.05, 0.06, 0.11, 1.0);

bool is_enemy_pixel(vec4 c) {
	if (c.a < 0.5) return false;
	// Robust chroma-key check for Layer-3 magenta terrain depth occluder (#FF00FF)
	if (c.r > 0.72 && c.b > 0.72 && c.g < 0.28) return false;
	return true;
}

void fragment() {
	vec2 px_size = 1.0 / vec2(textureSize(TEXTURE, 0));
	vec4 center = texture(TEXTURE, UV);

	if (is_enemy_pixel(center)) {
		COLOR = vec4(center.rgb, 1.0);
	} else {
		// Check 4 cardinal neighbors at exact 1-pixel step in the 320x180 buffer!
		bool n_up = is_enemy_pixel(texture(TEXTURE, UV + vec2(0.0, -px_size.y)));
		bool n_dn = is_enemy_pixel(texture(TEXTURE, UV + vec2(0.0, px_size.y)));
		bool n_lt = is_enemy_pixel(texture(TEXTURE, UV + vec2(-px_size.x, 0.0)));
		bool n_rt = is_enemy_pixel(texture(TEXTURE, UV + vec2(px_size.x, 0.0)));

		// Only outline on empty background or occluder border (crisp 1px pixel-art ink line!)
		if (n_up || n_dn || n_lt || n_rt) {
			COLOR = outline_color;
		} else {
			COLOR = vec4(0.0, 0.0, 0.0, 0.0);
		}
	}
}
