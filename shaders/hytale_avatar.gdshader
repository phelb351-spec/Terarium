shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, cull_back;

// =========================================================================
// TERARIUM — AUTHENTIC HYTALE CHARACTER SHADER ("FLAT" PAINTERLY MODE!)
// Follows Hypixel Studios' official modeling guide:
// - Soft "Flat" character shading erases harsh boxy cube-edge darkness so
//   baked painterly shading & colored shadows inside the diffuse atlas shine!
// - Colored violet-blue shadows + warm golden sunlight + dynamic Day/Night!
// - Optional hit-flash & emissive glow (for Demonite/Crimtane weapons!).
// =========================================================================

uniform sampler2D avatar_tex : source_color, filter_linear, repeat_disable;
uniform float alpha_cutout = 0.0;
uniform float preview_lit = 0.0;
uniform float hit_flash = 0.0;
uniform vec3 sun_tint : source_color = vec3(1.06, 1.02, 0.94);
uniform vec3 ambient_tint : source_color = vec3(0.66, 0.64, 0.78);

varying vec3 v_tint;
varying float v_ao;

void vertex() {
	v_tint = COLOR.rgb;
	v_ao = COLOR.a;
}

void fragment() {
	vec4 tex = texture(avatar_tex, UV);
	if (alpha_cutout > 0.5) {
		ALPHA = tex.a;
		ALPHA_SCISSOR_THRESHOLD = 0.30;
	}
	float ao = mix(0.76, 1.0, clamp(v_ao, 0.0, 1.0));
	vec3 base = clamp(tex.rgb * v_tint * ao, vec3(0.01), vec3(1.0));
	base = mix(base, vec3(1.0, 0.25, 0.20), clamp(hit_flash, 0.0, 1.0));
	ALBEDO = base;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	if (preview_lit > 0.5) {
		EMISSION = base * 0.28 + vec3(0.14, 0.13, 0.10) * fres;
	} else {
		float rim_k = clamp(dot(sun_tint, vec3(0.333)), 0.08, 1.0);
		EMISSION = vec3(0.04, 0.05, 0.07) * fres * rim_k + vec3(0.65, 0.10, 0.08) * hit_flash;
	}
	ROUGHNESS = 0.88;
	SPECULAR = 0.04;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Hytale "Flat" organic wrap lighting: eliminates harsh cube side-face blackouts!
		float ndl = dot(NORMAL, LIGHT);
		float wrap = smoothstep(-0.62, 0.68, ndl);
		float sh = mix(0.56, 1.0, ATTENUATION);
		float lit_mask = mix(mix(0.35, 1.0, wrap) * sh, mix(0.55, 1.0, wrap), preview_lit);
		DIFFUSE_LIGHT += mix(ambient_tint, sun_tint, lit_mask);
	} else {
		float ndl_p = max(dot(NORMAL, LIGHT), 0.28);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl_p * 0.42;
	}
}
