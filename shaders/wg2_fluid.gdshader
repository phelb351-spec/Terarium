shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, depth_draw_opaque, cull_disabled;

// =========================================================================
// WORLDGEN V2 — FLUID SHADER (Crystal Turquoise Water & Molten Lava!)
// =========================================================================

uniform sampler2DArray tex_array : source_color, filter_nearest, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.68, 0.84, 0.93);
uniform vec3 tod_light : source_color = vec3(0.95, 0.92, 0.84);
uniform float fog_start = 36.0;
uniform float fog_end = 82.0;

varying vec3 v_world_pos;
varying float v_layer;
varying float v_emissive;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp.y += sin(TIME * 2.2 + wp.x * 0.7 + wp.z * 0.6) * 0.04;
	v_world_pos = wp;
	v_layer = UV2.x;
	v_emissive = UV2.y;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0));
}

void fragment() {
	vec2 flow_uv = UV + vec2(TIME * 0.055, TIME * 0.038);
	vec2 flow_uv2 = UV * 0.75 - vec2(TIME * 0.032, TIME * 0.044);
	vec4 tex = texture(tex_array, vec3(flow_uv, floor(v_layer + 0.5)));
	vec4 tex2 = texture(tex_array, vec3(flow_uv2, floor(v_layer + 0.5)));
	vec3 col = mix(tex.rgb, tex2.rgb, 0.35);
	float alpha = 0.80;
	if (v_emissive > 0.5) {
		float pulse = 1.18 + 0.16 * sin(TIME * 3.0 + v_world_pos.x * 0.55 + v_world_pos.z * 0.45);
		col = mix(col * pulse, vec3(1.0, 0.72, 0.22), smoothstep(0.55, 0.95, tex.r) * 0.38);
		alpha = 0.98;
	} else {
		// Stylized Hytale turquoise Fresnel reflection + gentle sunlit caustic sparkle!
		vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
		float ndv = clamp(abs(dot(normalize(NORMAL), view_dir)), 0.0, 1.0);
		float fresnel = pow(1.0 - ndv, 3.0);
		float ripple = sin(v_world_pos.x * 2.4 + TIME * 2.2) * cos(v_world_pos.z * 2.1 - TIME * 1.9);
		float sparkle = smoothstep(0.76, 0.96, ripple) * 0.18;

		col *= clamp(tod_light, vec3(0.10, 0.16, 0.28), vec3(1.05));
		col = mix(col, fog_color * 1.05, fresnel * 0.42);
		col += tod_light * sparkle;
		alpha = mix(0.72, 0.92, fresnel);

		float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
		float fog_t = smoothstep(fog_start, fog_end, dist);
		col = mix(col, fog_color, clamp(fog_t * 0.85, 0.0, 0.85));
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ALPHA = alpha;
}
