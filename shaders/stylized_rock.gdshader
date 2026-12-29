shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.10 — CEL-SHADED MOSSY CLIFF BOULDERS + BAKED SHADOWS
// =========================================================================

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D shadow_map : filter_linear, repeat_disable;
uniform vec4 shadow_rect = vec4(-110.0, -110.0, 0.004545, 220.0);
uniform vec3 fog_color : source_color = vec3(0.54, 0.80, 0.99);
uniform float rock_scale = 0.045;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.78;

const vec3 SUN_DIR = vec3(0.68, 0.62, 0.38);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_lit;
varying float v_fog;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(v_world_normal, normalize(SUN_DIR));
	v_lit = smoothstep(-0.08, 0.28, ndl);
	float cam_d = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 185.0) / 290.0, 0.0, 0.78);
}

void fragment() {
	vec3 an = abs(v_world_normal);
	vec2 ruv = (an.x > an.z) ? v_world_pos.zy * rock_scale : v_world_pos.xy * rock_scale;
	if (an.y > max(an.x, an.z)) {
		ruv = v_world_pos.xz * rock_scale;
	}
	vec3 rock_tex = texture(rock_albedo, ruv).rgb;
	vec3 rock = mix(rock_tex * vec3(0.84, 0.87, 0.93), vec3(0.58, 0.63, 0.72), 0.36);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	vec3 moss_tex = texture(grass_albedo, v_world_pos.xz * 0.13).rgb;
	vec3 moss = mix(vec3(0.42, 0.78, 0.28), moss_tex * vec3(1.04, 1.08, 0.96), 0.28);
	float moss_mask = smoothstep(0.60, 0.78, up) * moss_amount;

	vec2 sh_uv = (v_world_pos.xz - shadow_rect.xy) * shadow_rect.z;
	float cast_lit = 1.0;
	if (sh_uv.x > 0.01 && sh_uv.x < 0.99 && sh_uv.y > 0.01 && sh_uv.y < 0.99) {
		cast_lit = smoothstep(0.28, 0.65, texture(shadow_map, sh_uv).r);
	}

	float cel = smoothstep(0.28, 0.62, min(v_lit, mix(0.65, 1.0, cast_lit)));
	float shade = mix(0.46, 1.08, cel);
	vec3 tint = mix(vec3(0.58, 0.76, 1.04), vec3(1.06, 1.02, 0.90), cel);
	vec3 col = mix(rock, moss, moss_mask) * shade * tint;
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(0.95)), fog_color, v_fog);
}
