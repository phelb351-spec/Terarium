shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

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
uniform float dither_amount : hint_range(0.0, 1.0) = 0.88;
uniform float flash_white : hint_range(0.0, 1.0) = 0.0;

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

void vertex() {
	// Extract world-space splat center and anisotropic radius from MODEL_MATRIX!
	vec3 splat_center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);

	// Internal translucent-core splats (COLOR.a in 0.16..0.28: Slime golden orb & Seelie pearl core!)
	// Pull center toward camera in world space past the translucent outer shell -> ONE perfect core from ALL 360°!
	if (COLOR.a > 0.15 && COLOR.a < 0.29) {
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - splat_center);
		splat_center += to_cam * 0.78;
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
	// Hard-pixel circular Gaussian Splat footprint (ZERO blur, organic hand-drawn pixel cluster!)
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	float bayer = bayer4x4(FRAGCOORD.xy);

	// Subtle organic stipple cutoff right at outer splat edge (0.82..1.0)
	if (r2 > 1.0 || (r2 > 0.80 && bayer > (1.0 - r2) * 5.0)) {
		discard;
	}

	if (v_is_emissive > 0.5) {
		// Luminous glowing pixel-art core / eyes / lantern / wisp with crisp warm rim + bright center!
		float core = 1.0 - smoothstep(0.0, 0.65, r2);
		vec3 edge_col = v_base_col * vec3(0.82, 0.72, 0.68);
		vec3 glow = mix(edge_col, v_base_col, step(0.22, core + (bayer - 0.5) * 0.22));
		glow = mix(glow, vec3(1.0, 0.99, 0.90), step(0.68, core + (bayer - 0.5) * 0.22));
		ALBEDO = clamp(glow, vec3(0.0), vec3(1.0));
	} else {
		// 3D normal + slight splat spherical curvature for tactile hand-shaded pixel volume!
		vec3 wn = normalize(v_world_normal);
		float ndl = dot(wn, normalize(sun_dir));
		float hemi = wn.y * 0.16 + 0.08;
		float sphere_dome = (1.0 - r2) * 0.10;
		float shade = clamp(ndl * 0.50 + 0.44 + hemi + sphere_dome + (v_splat_seed - 0.5) * 0.06, 0.0, 1.0);

		// Strict 4-step quantized pixel-art tone ladder with Bayer 4x4 ordered dithering!
		float scaled = shade * 3.0;
		int low_i = int(floor(scaled));
		int high_i = min(low_i + 1, 3);
		float frac = fract(scaled);
		int band = (frac > mix(0.5, bayer, dither_amount)) ? high_i : low_i;

		// Retro hue-shifted shade ramp: deep cool purple-teal shadow -> dark -> mid -> warm sunlit highlight!
		vec3 col = v_base_col;
		if (band == 0) {
			col = v_base_col * vec3(0.42, 0.44, 0.58);
		} else if (band == 1) {
			col = v_base_col * vec3(0.70, 0.71, 0.80);
		} else if (band == 2) {
			col = v_base_col * vec3(0.98, 0.98, 0.96);
		} else {
			col = mix(v_base_col * vec3(1.16, 1.14, 1.04), vec3(1.0, 0.98, 0.88), 0.22);
		}

		if (flash_white > 0.05) {
			col = mix(col, vec3(1.0, 1.0, 1.0), flash_white);
		}
		ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	}
}
