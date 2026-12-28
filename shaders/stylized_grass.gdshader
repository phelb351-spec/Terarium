shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// =========================================================================
// WATERCOLOR 3D GRASS CARPET SHADER (Prints 1, 3, 4 — 60 FPS Mobile!)
// - Zero per-pixel procedural noise loops!
// - Samples the EXACT same macro_wash + grass base tone as the terrain beneath
//   so blades melt seamlessly like an animated watercolor painting swaying in wind gusts!
// - Smooth distance shrink near outer ring edge so blades fade gracefully instead of popping!
// =========================================================================

uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_base_cool : source_color = vec3(0.20, 0.50, 0.20);
uniform vec3 grass_base_warm : source_color = vec3(0.36, 0.63, 0.22);
uniform vec3 grass_tip_sun : source_color = vec3(0.48, 0.72, 0.25);
uniform float wind_strength = 0.20;
uniform float fade_start = 26.0;
uniform float fade_end = 36.0;

varying vec3 v_col;
varying float v_tip;

void vertex() {
	v_tip = clamp(UV.y, 0.0, 1.0);
	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	// Smooth distance shrink at edge of dynamic grass ring (ZERO pop-in!)
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX *= dist_scale;

	// Sweeping watercolor wind waves rolling across the meadow!
	float gust = sin(TIME * 2.1 + inst_world.x * 0.18 + inst_world.z * 0.14) * 0.65
		+ sin(TIME * 3.6 + inst_world.x * 0.42 - inst_world.z * 0.30) * 0.35;
	VERTEX.x += gust * wind_strength * v_tip * v_tip * dist_scale;
	VERTEX.z += gust * wind_strength * 0.55 * v_tip * v_tip * dist_scale;

	// Sample exact watercolor meadow wash in VERTEX shader (super cheap!)
	float wash = texture(macro_wash, inst_world.xz * 0.0085).r;
	float wash2 = texture(macro_wash, inst_world.xz * 0.026 + vec2(0.41, 0.23)).r;
	float mt = smoothstep(0.25, 0.76, wash * 0.70 + wash2 * 0.30);

	vec3 base_c = mix(grass_base_cool, grass_base_warm, mt);
	vec3 tip_c = mix(base_c * 1.15, grass_tip_sun, 0.55 + gust * 0.18);
	v_col = mix(base_c * 0.90, tip_c, v_tip);

	// Soft upward normals so blades blend smoothly like watercolor strokes!
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = clamp(v_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
}

void light() {
	float ndl = dot(NORMAL, LIGHT) * ATTENUATION;
	float soft_cel = smoothstep(-0.14, 0.30, ndl) * 0.56 + smoothstep(0.32, 0.68, ndl) * 0.30 + 0.26;
	vec3 light_tint = mix(vec3(0.70, 0.82, 1.0), vec3(1.04, 1.01, 0.93), smoothstep(0.28, 0.88, soft_cel));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * soft_cel * light_tint * 0.54;
}
