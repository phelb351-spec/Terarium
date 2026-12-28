shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// =========================================================================
// TERARIUM v0.4 — PAINTED WILDFLOWER ATLAS SHADER (Prints 1, 3, 4!)
// - Picks 1 of 4 painted species from wildflower_atlas.png via INSTANCE_CUSTOM.xy
//   (Red Poppies w/ black center, Golden Buttercups, White Daisies, Blue Forget-me-nots)
// - Synchronized wind wave with 3D grass beneath + smooth distance shrink!
// =========================================================================

uniform sampler2D flower_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength = 0.22;
uniform float fade_start = 24.0;
uniform float fade_end = 36.0;

varying vec2 v_uv;

void vertex() {
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX *= dist_scale;

	float wave = sin(TIME * 2.0 + inst_world.x * 0.14 + inst_world.z * 0.11) * 0.68
		+ sin(TIME * 3.4 + inst_world.x * 0.34 - inst_world.z * 0.26) * 0.15;
	float bend = tip * tip * dist_scale;
	VERTEX.x += wave * wind_strength * bend;
	VERTEX.z += wave * wind_strength * 0.55 * bend;

	// Atlas quadrant offset passed in INSTANCE_CUSTOM.xy (0.0 or 0.5)
	v_uv = UV * 0.5 + INSTANCE_CUSTOM.xy;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 tex = texture(flower_atlas, v_uv);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALBEDO = tex.rgb;
	ROUGHNESS = 0.95;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float lit = 0.40 + smoothstep(-0.08, 0.22, ndl) * 0.44 + smoothstep(0.32, 0.66, ndl) * 0.20;
	vec3 tint = mix(vec3(0.68, 0.78, 0.98), vec3(1.04, 1.00, 0.91), smoothstep(0.42, 0.88, lit));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * lit * tint * 0.80;
}
