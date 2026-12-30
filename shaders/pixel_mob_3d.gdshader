shader_type spatial;
render_mode unshaded, fog_disabled, cull_back, depth_draw_always;

// =========================================================================
// TERARIUM — CRISP 3D PIXEL-ART MOB SHADER (pixelart-gaussiansplat-godot!)
// - Renders clean articulated 3D creature meshes onto the low-res 300p
//   EnemyPixelViewport with ZERO noisy point-cloud confetti!
// - 4-band quantized retro shading + Bayer 4x4 dithering + emissive eyes/cores
//   (COLOR.a < 0.5 => emissive unshaded glow, COLOR.a >= 0.5 => shaded!).
// =========================================================================

uniform vec3 sun_dir = vec3(0.55, 0.72, 0.42);
uniform float dither_amount : hint_range(0.0, 1.0) = 0.65;
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_col;
varying vec3 v_world_n;
varying float v_emissive;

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

void vertex() {
	mat3 rot_m = mat3(
		normalize(MODEL_MATRIX[0].xyz),
		normalize(MODEL_MATRIX[1].xyz),
		normalize(MODEL_MATRIX[2].xyz)
	);
	v_world_n = normalize(rot_m * NORMAL);
	v_col = COLOR.rgb;
	v_emissive = step(COLOR.a, 0.5);
}

void fragment() {
	vec3 col = v_col;
	if (v_emissive > 0.5) {
		col = v_col * 1.12;
	} else {
		vec3 wn = normalize(v_world_n);
		float ndl = dot(wn, normalize(sun_dir));
		float shade = clamp(ndl * 0.45 + wn.y * 0.16 + 0.52, 0.0, 1.0);
		float bayer = bayer4x4(FRAGCOORD.xy);
		float scaled = shade * 3.0;
		int lo = int(floor(scaled));
		int hi = min(lo + 1, 3);
		int band = (fract(scaled) > mix(0.5, bayer, dither_amount)) ? hi : lo;
		if (band == 0) {
			col = v_col * vec3(0.62, 0.65, 0.80);
		} else if (band == 1) {
			col = v_col * vec3(0.84, 0.85, 0.92);
		} else if (band == 2) {
			col = v_col * vec3(1.00, 1.00, 1.00);
		} else {
			col = mix(v_col * vec3(1.12, 1.10, 1.04), vec3(1.0, 0.98, 0.92), 0.14);
		}
	}
	if (flash_white > 0.05) {
		col = mix(col, vec3(1.0), flash_white);
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
}
