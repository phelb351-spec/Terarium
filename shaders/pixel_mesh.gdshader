shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.16 — CRISP 3D PIXEL-ART MESH SHADER!
// - Renders articulated 3D character meshes inside the 300p EnemyPixelViewport
//   with razor-sharp nearest-neighbor pixel-art textures (ZERO blur, ZERO
//   splat Z-fighting / chuvisco, ZERO white-bg bleed!).
// - Preserves 100% of authentic hand-drawn 16-bit colors on lit surfaces
//   while adding clean quantized retro shading + Bayer 4x4 shadow dithering.
// - Alpha cutout supports delicate pixel-art hair tips, bangs, lace & ears.
// - EnemyPixelViewport composite shader adds the crisp 1px pixel-art ink outline.
// =========================================================================

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform vec3 sun_dir = vec3(0.55, 0.65, 0.52);
uniform float dither_amount : hint_range(0.0, 1.0) = 0.72;
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_normal;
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
	v_world_normal = normalize(rot_m * NORMAL);
	v_emissive = COLOR.r;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.5) {
		discard;
	}

	vec3 base_col = tex.rgb;
	if (v_emissive > 0.5) {
		ALBEDO = clamp(base_col * 1.08, vec3(0.0), vec3(1.0));
	} else {
		// Flip normal on back-facing thin geometry (hair capes, skirt undersides)
		vec3 wn = normalize(v_world_normal);
		if (!FRONT_FACING) {
			wn = -wn;
		}
		// Keep front-lit artwork true to its hand-painted shading; add clean
		// quantized 3D depth shadow on turned-away / underside surfaces!
		vec3 cam_dir = normalize(CAMERA_POSITION_WORLD - (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
		float ndl = dot(wn, normalize(sun_dir));
		float ndv = max(dot(wn, cam_dir), 0.0);
		float light = clamp(ndl * 0.36 + ndv * 0.24 + wn.y * 0.12 + 0.44, 0.0, 1.0);

		float bayer = bayer4x4(FRAGCOORD.xy);
		float scaled = light * 2.5;
		int low_i = int(floor(scaled));
		int high_i = min(low_i + 1, 2);
		float frac = fract(scaled);
		int band = (frac > mix(0.5, bayer, dither_amount)) ? high_i : low_i;

		vec3 col = base_col;
		if (band == 0) {
			// Cool retro pixel-art shadow (preserves hues, never crushes to muddy grey!)
			col = base_col * vec3(0.76, 0.77, 0.87);
		} else if (band == 1) {
			// True hand-painted midtone
			col = base_col * vec3(0.96, 0.96, 0.98);
		} else {
			// Crisp sunlit accent (very gentle so anime skin & eyes never blow out!)
			col = base_col * vec3(1.04, 1.03, 1.01);
		}

		if (flash_white > 0.05) {
			col = mix(col, vec3(1.0, 1.0, 1.0), flash_white);
		}
		ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	}
}
