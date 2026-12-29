shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.9 — HYTALE / GHIBLI SCULPTED MOSSY ROCKS & CLIFF BOULDERS
// - Unified golden afternoon SUN_DIR + crisp warm/cool cel shadow planes!
// - Bright pastel moss caps matching meadow grass!
// =========================================================================

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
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
	v_lit = smoothstep(-0.14, 0.34, ndl);
	float cam_d = length(v_world_pos - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 185.0) / 295.0, 0.0, 0.78);
}

void fragment() {
	vec3 an = abs(v_world_normal);
	vec2 ruv = (an.x > an.z) ? v_world_pos.zy * rock_scale : v_world_pos.xy * rock_scale;
	if (an.y > max(an.x, an.z)) {
		ruv = v_world_pos.xz * rock_scale;
	}
	vec3 rock_tex = texture(rock_albedo, ruv).rgb;
	vec3 rock = mix(rock_tex * vec3(0.84, 0.87, 0.92), vec3(0.58, 0.63, 0.70), 0.36);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	vec3 moss_tex = texture(grass_albedo, v_world_pos.xz * 0.13).rgb;
	vec3 moss = mix(vec3(0.42, 0.76, 0.30), moss_tex * vec3(1.06, 1.08, 1.00), 0.30);
	float moss_mask = smoothstep(0.60, 0.78, up) * moss_amount;

	float shade = mix(0.58, 1.08, v_lit);
	vec3 tint = mix(vec3(0.68, 0.82, 1.04), vec3(1.06, 1.02, 0.90), v_lit);
	vec3 col = mix(rock, moss, moss_mask) * shade * tint;
	ALBEDO = mix(clamp(col, vec3(0.0), vec3(0.95)), fog_color, v_fog);
}
