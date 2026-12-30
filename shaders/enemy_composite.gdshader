shader_type canvas_item;

// Composites the low-res EnemyPixelViewport over the full-resolution 3D world!
// Based on yanhuifair/pixelart-gaussiansplat-godot:
// 1) Discards transparent pixels & Layer-3 magenta (#FF00FF) depth occluders (terrain, trees, props, hero)
// 2) Draws a crisp 1px self-colored dark ink outline (ps_ink) around every visible mob silhouette!

bool is_enemy_pixel(vec4 c) {
	if (c.a < 0.5) return false;
	// Robust chroma-key check for Layer-3 magenta depth occluder (#FF00FF)
	if (c.r > 0.68 && c.b > 0.68 && c.g < 0.32) return false;
	return true;
}

bool is_occluder_pixel(vec4 c) {
	return (c.a >= 0.5 && c.r > 0.68 && c.b > 0.68 && c.g < 0.32);
}

void fragment() {
	vec2 px_size = 1.0 / vec2(textureSize(TEXTURE, 0));
	vec4 center = texture(TEXTURE, UV);

	if (is_enemy_pixel(center)) {
		COLOR = vec4(center.rgb, 1.0);
	} else if (is_occluder_pixel(center)) {
		// Strictly behind a foreground tree, terrain block, hero, or workbench -> NEVER bleed!
		COLOR = vec4(0.0, 0.0, 0.0, 0.0);
	} else {
		vec4 c_up = texture(TEXTURE, UV + vec2(0.0, -px_size.y));
		vec4 c_dn = texture(TEXTURE, UV + vec2(0.0, px_size.y));
		vec4 c_lt = texture(TEXTURE, UV + vec2(-px_size.x, 0.0));
		vec4 c_rt = texture(TEXTURE, UV + vec2(px_size.x, 0.0));

		vec3 ink_src = vec3(0.0);
		float hit = 0.0;
		if (is_enemy_pixel(c_up)) { ink_src = c_up.rgb; hit = 1.0; }
		else if (is_enemy_pixel(c_dn)) { ink_src = c_dn.rgb; hit = 1.0; }
		else if (is_enemy_pixel(c_lt)) { ink_src = c_lt.rgb; hit = 1.0; }
		else if (is_enemy_pixel(c_rt)) { ink_src = c_rt.rgb; hit = 1.0; }

		if (hit > 0.5) {
			// Self-colored retro pixel-art ink (ps_ink: darker tinted shade of the silhouette edge)
			vec3 ink = clamp(ink_src * vec3(0.28, 0.26, 0.36), vec3(0.04, 0.04, 0.08), vec3(0.32));
			COLOR = vec4(ink, 1.0);
		} else {
			COLOR = vec4(0.0, 0.0, 0.0, 0.0);
		}
	}
}
