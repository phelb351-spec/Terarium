shader_type canvas_item;

// =========================================================================
// TERARIUM — TRUE pixelart-gaussiansplat-godot 2x SUPERSAMPLED COMPOSITE!
// Reads 640x360 EnemyPixelViewport -> outputs crisp 320x180 art pixels:
// 1) Strict Layer-3 magenta (#FF00FF) depth occluder rejection (ZERO bleed!)
// 2) 2x2 supersample coverage + anti-speckle color selection (eliminates Z-fight dots!)
// 3) Crisp 1-art-pixel self-colored retro ink outline (ps_ink) around silhouettes!
// =========================================================================

bool is_occluder(vec4 c) {
	return (c.a >= 0.5 && c.r > 0.68 && c.b > 0.68 && c.g < 0.32);
}

bool is_enemy(vec4 c) {
	return (c.a >= 0.5 && !is_occluder(c));
}

// Evaluates one 320x180 art pixel from its 2x2 supersampled texels in the 640x360 buffer.
// Returns vec4(rgb, state): state = 1.0 (solid enemy), -1.0 (occluded), 0.0 (empty sky)
vec4 eval_art_cell(sampler2D tex, vec2 cell, vec2 src_size) {
	vec2 base = cell * 2.0;
	vec4 s0 = texture(tex, (clamp(base + vec2(0.0, 0.0), vec2(0.0), src_size - 1.0) + 0.5) / src_size);
	vec4 s1 = texture(tex, (clamp(base + vec2(1.0, 0.0), vec2(0.0), src_size - 1.0) + 0.5) / src_size);
	vec4 s2 = texture(tex, (clamp(base + vec2(0.0, 1.0), vec2(0.0), src_size - 1.0) + 0.5) / src_size);
	vec4 s3 = texture(tex, (clamp(base + vec2(1.0, 1.0), vec2(0.0), src_size - 1.0) + 0.5) / src_size);

	int occ_cnt = int(is_occluder(s0)) + int(is_occluder(s1)) + int(is_occluder(s2)) + int(is_occluder(s3));
	int enm_cnt = int(is_enemy(s0)) + int(is_enemy(s1)) + int(is_enemy(s2)) + int(is_enemy(s3));

	if (occ_cnt >= 2 && occ_cnt >= enm_cnt) {
		return vec4(0.0, 0.0, 0.0, -1.0);
	}
	if (enm_cnt < 2) {
		return vec4(0.0, 0.0, 0.0, 0.0);
	}

	// Anti-speckle majority-vote / medoid color among valid enemy samples
	// (picks the sample closest to the other solid samples — kills stray Z-fight dots!)
	vec3 cols[4];
	int n = 0;
	if (is_enemy(s0)) { cols[n] = s0.rgb; n++; }
	if (is_enemy(s1)) { cols[n] = s1.rgb; n++; }
	if (is_enemy(s2)) { cols[n] = s2.rgb; n++; }
	if (is_enemy(s3)) { cols[n] = s3.rgb; n++; }

	vec3 best = cols[0];
	float best_d = 1e9;
	for (int i = 0; i < 4; i++) {
		if (i >= n) break;
		float d = 0.0;
		for (int j = 0; j < 4; j++) {
			if (j >= n) break;
			vec3 diff = cols[i] - cols[j];
			d += dot(diff, diff);
		}
		if (d < best_d) {
			best_d = d;
			best = cols[i];
		}
	}
	return vec4(best, 1.0);
}

void fragment() {
	vec2 src_size = vec2(textureSize(TEXTURE, 0));
	vec2 art_size = src_size * 0.5;
	vec2 cell = floor(UV * art_size);

	vec4 center = eval_art_cell(TEXTURE, cell, src_size);
	if (center.a > 0.5) {
		COLOR = vec4(center.rgb, 1.0);
	} else if (center.a < -0.5) {
		// Strictly behind a foreground tree, terrain block, hero, or workbench -> NEVER bleed!
		COLOR = vec4(0.0, 0.0, 0.0, 0.0);
	} else {
		vec4 c_up = eval_art_cell(TEXTURE, cell + vec2(0.0, -1.0), src_size);
		vec4 c_dn = eval_art_cell(TEXTURE, cell + vec2(0.0,  1.0), src_size);
		vec4 c_lt = eval_art_cell(TEXTURE, cell + vec2(-1.0, 0.0), src_size);
		vec4 c_rt = eval_art_cell(TEXTURE, cell + vec2( 1.0, 0.0), src_size);

		vec3 ink_src = vec3(0.0);
		float hit = 0.0;
		if (c_up.a > 0.5) { ink_src = c_up.rgb; hit = 1.0; }
		else if (c_dn.a > 0.5) { ink_src = c_dn.rgb; hit = 1.0; }
		else if (c_lt.a > 0.5) { ink_src = c_lt.rgb; hit = 1.0; }
		else if (c_rt.a > 0.5) { ink_src = c_rt.rgb; hit = 1.0; }

		if (hit > 0.5) {
			// Self-colored retro pixel-art ink (ps_ink from pixelart-gaussiansplat-godot)
			vec3 ink = clamp(ink_src * vec3(0.30, 0.28, 0.38), vec3(0.05, 0.05, 0.09), vec3(0.34));
			COLOR = vec4(ink, 1.0);
		} else {
			COLOR = vec4(0.0, 0.0, 0.0, 0.0);
		}
	}
}
