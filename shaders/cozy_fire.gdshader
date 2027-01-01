shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;

// =========================================================================
// TERARIUM — STYLIZED COZY HYTALE FLAME SHADER
// Animated layered teardrop flame tongues with crisp warm stepped palette:
// luminous cream core -> bright gold -> vivid cozy orange -> ember crimson!
// =========================================================================

uniform float flicker_speed = 5.4;
uniform float phase_offset = 0.0;
uniform float intensity = 1.05;
uniform float pixel_steps = 18.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	// Lightly quantize UVs for crisp cozy Hytale/pixel-art flame motion
	vec2 q_uv = floor(UV * vec2(pixel_steps, pixel_steps * 1.35)) / vec2(pixel_steps, pixel_steps * 1.35);
	float t = TIME * flicker_speed + phase_offset;

	// UV.y = 0 at top of Godot QuadMesh, UV.y = 1 at bottom -> flip so h=0 is base, h=1 is tip!
	float h = 1.0 - q_uv.y;
	float x = (q_uv.x - 0.5) * 2.0;

	// Swaying horizontal flame tongues stronger toward the tip
	float sway = sin(t * 1.35 + h * 4.2) * 0.14 * h + sin(t * 2.6 + h * 7.5) * 0.08 * h;
	x += sway;

	// Rising organic flame noise
	float n1 = vnoise(vec2(x * 2.6 + 4.0, h * 3.8 - t * 1.65));
	float n2 = vnoise(vec2(x * 5.2 - 2.1, h * 6.5 - t * 2.45));
	float flame_noise = n1 * 0.65 + n2 * 0.35;

	// Tapered teardrop width profile (wide glowing base -> pointed dancing tip)
	float base_round = smoothstep(0.0, 0.18, h);
	float taper = pow(clamp(1.0 - h, 0.0, 1.0), 0.78);
	float half_w = mix(0.32, 0.72, base_round) * taper;
	half_w += (flame_noise - 0.44) * 0.42 * smoothstep(0.05, 0.75, h);

	float dist = abs(x) / max(half_w, 0.001);
	float body_mask = 1.0 - smoothstep(0.76, 1.02, dist);
	// Crisp teardrop top cutoff modulated by rising flame licks
	float tip_cut = 1.0 - smoothstep(0.68 + flame_noise * 0.30, 0.92 + flame_noise * 0.18, h);
	// Soft bottom tuck so base nests smoothly into embers
	float bot_cut = smoothstep(0.0, 0.08, h);
	float mask = body_mask * tip_cut * bot_cut;

	if (mask < 0.08) {
		discard;
	}

	// Temperature gradient: hottest at lower center, coolest crimson at outer tips
	float heat = clamp((1.0 - dist * 0.72) * (1.0 - h * 0.78) + (flame_noise - 0.5) * 0.24, 0.0, 1.0);

	// 4-band stylized Hytale flame palette
	vec3 col_crimson = vec3(0.78, 0.19, 0.07);
	vec3 col_orange  = vec3(0.98, 0.42, 0.09);
	vec3 col_gold    = vec3(1.00, 0.78, 0.20);
	vec3 col_cream   = vec3(1.00, 0.96, 0.76);

	vec3 col = col_crimson;
	if (heat > 0.24) {
		col = col_orange;
	}
	if (heat > 0.46) {
		col = col_gold;
	}
	if (heat > 0.68) {
		col = col_cream;
	}

	ALBEDO = col * intensity;
	ALPHA = smoothstep(0.08, 0.36, mask) * mix(0.86, 1.0, heat);
}
