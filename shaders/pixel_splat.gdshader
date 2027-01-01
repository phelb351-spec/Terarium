shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_always;

// =========================================================================
// TERARIUM v0.11 — TRUE 3D PIXEL-ART GAUSSIAN SPLATTING SHADER!
// - Renders instanced 3D Gaussian Splats (camera-facing ellipsoidal particles)
//   inside the crunchy low-res EnemyPixelViewport!
// - 3 Pixel-Art Locks:
//   1) HARD PIXELS: opaque circular/ellipsoidal splat disc (discard outside ->
//      writes hardware Z-buffer => ZERO depth sorting, 60 FPS Android!)
//   2) QUANTIZED PALETTE SHADING: snaps every splat into 4 crisp hand-drawn
//      retro pixel-art tones (deep cool shadow -> dark -> mid -> warm highlight)
//   3) BAYER 4x4 DITHERING: stippled retro light/shadow transitions!
// - INSTANCE_CUSTOM.xyz = true 3D splat normal (rotates cleanly with limbs!)
// - COLOR.rgb = per-splat color; COLOR.a < 0.25 => glowing emissive splat!
// =========================================================================

uniform vec3 sun_dir = vec3(0.68, 0.62, 0.38);
uniform float dither_amount : hint_range(0.0, 1.0) = 0.92;
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;
uniform float art_pixel_scale : hint_range(1.0, 4.0) = 2.0;
uniform float palette_steps : hint_range(4.0, 16.0) = 6.0;

varying vec3 v_base_col;
varying vec3 v_world_normal;
varying float v_is_emissive;
varying float v_splat_seed;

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

// Quantizes arbitrary 24-bit splat colors into crisp cohesive retro palette clusters!
vec3 quantize_palette(vec3 c, float steps) {
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float q_lum = floor(lum * steps + 0.5) / steps;
	vec3 ratio = c / max(lum, 0.001);
	vec3 snapped = clamp(ratio * q_lum, vec3(0.0), vec3(1.0));
	// Also snap RGB channels mildly so hue drift collapses into tight swatches
	return floor(snapped * (steps + 1.0) + 0.5) / (steps + 1.0);
}

void vertex() {
	// Extract world-space splat center and anisotropic radius from MODEL_MATRIX!
	vec3 splat_center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);

	// Internal translucent-core splats (COLOR.a in 0.16..0.28: Slime golden orb & Seelie pearl core!)
	// Pull center smoothly toward camera in world space past the outer shell -> ONE clean glowing core from ALL 360°!
	if (COLOR.a > 0.15 && COLOR.a < 0.29) {
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - splat_center);
		splat_center += to_cam * 0.58;
	}

	// True camera-facing Gaussian Splat billboard in world space (always crisp from any 360 angle!)
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 world_pos = splat_center + cam_right * (VERTEX.x * sx) + cam_up * (VERTEX.y * sy);

	// Transform to clip space via VIEW_MATRIX & PROJECTION_MATRIX
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(world_pos, 1.0));

	// Rotate the splat's baked local normal by the rig part's world rotation
	vec3 local_n = INSTANCE_CUSTOM.xyz;
	if (dot(local_n, local_n) < 0.01) {
		local_n = vec3(0.0, 1.0, 0.0);
	}
	mat3 rot_m = mat3(
		normalize(MODEL_MATRIX[0].xyz),
		normalize(MODEL_MATRIX[1].xyz),
		normalize(MODEL_MATRIX[2].xyz)
	);
	v_world_normal = normalize(rot_m * normalize(local_n));

	v_base_col = COLOR.rgb;
	v_is_emissive = step(COLOR.a, 0.30);
	v_splat_seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	// 1) HARD PIXELS: Crisp tight rounded-disc Gaussian Splat footprint (ZERO blur, ZERO soft fade!)
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	if (r2 > 0.94) {
		discard;
	}

	// Lock Bayer 4x4 strictly to the downsampled art-pixel grid so 2x2 supersampling NEVER scrambles dithering!
	vec2 art_coord = floor(FRAGCOORD.xy / max(art_pixel_scale, 1.0));
	float bayer = bayer4x4(art_coord);

	// Soften extreme chroma noise from raw photogrammetry/AI splats while keeping cohesive hues
	float luma = dot(v_base_col, vec3(0.299, 0.587, 0.114));
	vec3 pal_col = mix(vec3(luma), v_base_col, 0.90);
	pal_col = quantize_palette(pal_col, max(palette_steps, 7.0));

	if (v_is_emissive > 0.5) {
		// 3) DITHERED GLOW (lantern / core / eyes): crisp quantized luminance steps with Bayer stipple!
		float g_lvl = clamp(1.02 - r2 * 0.22, 0.0, 1.0) * 2.0;
		int gi = int(floor(g_lvl));
		float gf = fract(g_lvl);
		int gband = (gf > mix(0.5, bayer, 0.80)) ? min(gi + 1, 2) : gi;
		vec3 glow = pal_col * (gband == 0 ? 0.88 : (gband == 1 ? 1.02 : 1.15));
		if (gband == 2) {
			glow = mix(glow, vec3(1.0, 0.98, 0.88), 0.18);
		}
		ALBEDO = clamp(glow, vec3(0.0), vec3(1.0));
	} else {
		// 3) ORDERED BAYER 4x4 SHADOW DITHERING ("pontilhado") across a crisp cohesive 4-tone ramp!
		vec3 wn = normalize(v_world_normal);
		float ndl = dot(wn, normalize(sun_dir));
		float hemi = wn.y * 0.15 + 0.08;
		float shade = clamp(ndl * 0.46 + 0.54 + hemi, 0.0, 1.0);

		float scaled = shade * 3.0;
		int low_i = int(floor(scaled));
		int high_i = min(low_i + 1, 3);
		float frac = fract(scaled);
		int band = (frac > mix(0.5, bayer, dither_amount)) ? high_i : low_i;

		vec3 col = pal_col;
		if (band == 0) {
			// Cool indigo-violet pixel-art shadow (readable without crushing into mud)
			col = pal_col * vec3(0.58, 0.60, 0.78);
		} else if (band == 1) {
			// Cool mid shadow
			col = pal_col * vec3(0.80, 0.82, 0.92);
		} else if (band == 2) {
			// True palette midtone
			col = pal_col * vec3(1.00, 1.00, 0.99);
		} else {
			// Warm sunlit cream highlight
			col = mix(pal_col * vec3(1.12, 1.09, 1.02), vec3(1.0, 0.97, 0.89), 0.12);
		}

		if (flash_white > 0.05) {
			col = mix(col, vec3(1.0, 0.96, 0.90), flash_white);
		}
		ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	}
}
