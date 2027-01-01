shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, depth_draw_never, cull_disabled;

// =========================================================================
// WORLDGEN V2 — FLUID SHADER (Crystal Translucent Hytale Water & Molten Lava!)
// =========================================================================

uniform sampler2DArray tex_array : source_color, filter_nearest, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.58, 0.74, 0.86);
uniform vec3 tod_light : source_color = vec3(0.90, 0.87, 0.80);
uniform float fog_start = 34.0;
uniform float fog_end = 64.0;

varying vec3 v_world_pos;
varying float v_layer;
varying float v_emissive;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (UV2.y <= 0.5) {
		wp.y += sin(TIME * 2.1 + wp.x * 0.85 + wp.z * 0.65) * 0.032 + cos(TIME * 1.5 - wp.x * 0.55 + wp.z * 0.90) * 0.018;
	} else {
		wp.y += sin(TIME * 1.1 + wp.x * 0.5 + wp.z * 0.5) * 0.022;
	}
	v_world_pos = wp;
	v_layer = UV2.x;
	v_emissive = UV2.y;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0));
}

void fragment() {
	float is_lava = step(0.5, v_emissive);
	float spd = mix(0.048, 0.018, is_lava);
	vec2 flow_uv = UV + vec2(TIME * spd, TIME * spd * 0.68);
	vec2 flow_uv2 = UV * 0.78 - vec2(TIME * spd * 0.62, TIME * spd * 0.82);
	vec4 tex = texture(tex_array, vec3(flow_uv, floor(v_layer + 0.5)));
	vec4 tex2 = texture(tex_array, vec3(flow_uv2, floor(v_layer + 0.5)));
	vec3 col = mix(tex.rgb, tex2.rgb, 0.42);
	float alpha = 0.58;

	if (v_emissive > 0.5) {
		// Rich volcanic molten lava with glowing veins and dark cooling crust
		float pulse = 1.06 + 0.14 * sin(TIME * 2.6 + v_world_pos.x * 0.55 + v_world_pos.z * 0.45);
		float hot = smoothstep(0.45, 0.88, max(col.r, tex.r));
		col = mix(col * 0.88, vec3(1.0, 0.70, 0.20) * pulse, hot * 0.45);
		alpha = 0.98;
	} else {
		// True translucent crystal Hytale turquoise river water showing sandy bottom beneath!
		vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
		float ndv = clamp(abs(dot(normalize(NORMAL), view_dir)), 0.0, 1.0);
		float fresnel = pow(1.0 - ndv, 2.8);

		// Fluid domain-warped Hytale river ripples (organic shimmering bands, ZERO polka dots!)
		float warp = sin(v_world_pos.x * 0.42 - v_world_pos.z * 0.48 + TIME * 0.85) * 1.35 + cos(v_world_pos.x * 0.27 + v_world_pos.z * 0.34 - TIME * 0.65) * 0.85;
		float band1 = 1.0 - abs(sin(v_world_pos.x * 0.55 + v_world_pos.z * 1.15 + warp + TIME * 1.35));
		float band2 = 1.0 - abs(sin(v_world_pos.x * 1.05 - v_world_pos.z * 0.65 - warp * 0.7 - TIME * 1.10));
		float caust = pow(clamp(band1 * 0.65 + band2 * 0.55, 0.0, 1.0), 3.4);
		float foam = smoothstep(0.76, 0.96, band1 * band2);

		vec3 deep_teal = vec3(0.11, 0.47, 0.63);
		vec3 shallow_aqua = vec3(0.24, 0.71, 0.79);
		vec3 water_tint = mix(deep_teal, shallow_aqua, 0.54 + caust * 0.32);
		col = mix(water_tint, col * vec3(0.74, 0.95, 1.00), 0.24);

		vec3 day_l = clamp(tod_light, vec3(0.12, 0.18, 0.30), vec3(1.02));
		col *= day_l;
		col = mix(col, fog_color * 1.04, fresnel * 0.44);
		col += day_l * (caust * 0.11 + foam * 0.20);

		// See-through straight down (0.46), crisp sky reflection at low grazing angle (0.76)
		alpha = mix(0.46, 0.76, fresnel);

		float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
		float fog_t = smoothstep(fog_start, fog_end, dist);
		col = mix(col, fog_color, clamp(fog_t * 0.82, 0.0, 0.82));
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ALPHA = alpha;
}
