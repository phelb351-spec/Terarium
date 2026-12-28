shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.6 — UNSHADED SCULPTED CLIFF BOULDERS (60 FPS MOBILE!)
// =========================================================================

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 fog_color : source_color = vec3(0.44, 0.72, 0.96);
uniform float rock_scale = 0.042;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.72;

const vec3 SUN_DIR = vec3(0.50, 0.72, 0.48);

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_lit;
varying float v_fog;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(v_world_normal, normalize(SUN_DIR));
	v_lit = mix(0.60, 1.02, smoothstep(-0.14, 0.30, ndl));
	float cam_d = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 180.0) / 290.0, 0.0, 0.72);
}

void fragment() {
	vec3 an = abs(v_world_normal);
	vec2 ruv = (an.x > an.z) ? v_world_pos.zy * rock_scale : v_world_pos.xy * rock_scale;
	if (an.y > max(an.x, an.z)) {
		ruv = v_world_pos.xz * rock_scale;
	}
	vec3 rock_tex = texture(rock_albedo, ruv).rgb;
	vec3 rock = mix(rock_tex * vec3(0.74, 0.76, 0.81), vec3(0.48, 0.51, 0.56), 0.36);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	vec3 moss_tex = texture(grass_albedo, v_world_pos.xz * 0.12).rgb;
	vec3 moss = mix(vec3(0.30, 0.60, 0.25), moss_tex * vec3(0.76, 0.80, 0.72), 0.50);
	float moss_mask = smoothstep(0.62, 0.80, up) * moss_amount;

	vec3 tint = mix(vec3(0.76, 0.84, 0.96), vec3(1.03, 1.00, 0.92), clamp((v_lit - 0.60) / 0.42, 0.0, 1.0));
	vec3 col = mix(rock, moss, moss_mask) * v_lit * tint;
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(1.0)), fog_color, v_fog);
}
