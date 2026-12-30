shader_type spatial;
render_mode unshaded, fog_disabled, blend_mix, depth_draw_opaque, cull_disabled;

// =========================================================================
// WORLDGEN V2 — FLUID SHADER (Crystal Turquoise Water & Molten Lava!)
// =========================================================================

uniform sampler2DArray tex_array : source_color, filter_nearest, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.62, 0.85, 0.96);
uniform vec3 tod_light : source_color = vec3(1.0, 1.0, 1.0);
uniform float fog_start = 68.0;
uniform float fog_end = 152.0;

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
	vec2 flow_uv = UV + vec2(TIME * 0.06, TIME * 0.04);
	vec4 tex = texture(tex_array, vec3(flow_uv, floor(v_layer + 0.5)));
	vec3 col = tex.rgb;
	float alpha = 0.82;
	if (v_emissive > 0.5) {
		col *= 1.22 + 0.12 * sin(TIME * 3.0 + v_world_pos.x * 0.5);
		alpha = 0.98;
	} else {
		col *= clamp(tod_light, vec3(0.10, 0.16, 0.28), vec3(1.05));
		float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
		float fog_t = smoothstep(fog_start, fog_end, dist);
		col = mix(col, fog_color, clamp(fog_t * 0.85, 0.0, 0.85));
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ALPHA = alpha;
}
