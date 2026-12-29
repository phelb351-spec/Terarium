shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;

// =========================================================================
// TERARIUM v0.9 PASS 2 — SLENDER PASTEL GREEN & LIGHT PASTEL GREEN GRASS SEA
// - Exact vibrant pastel spring-green palette matching arg0wv & 4efghf!
// - ZERO chalky grey, ZERO dark swamp green, ZERO bare ground gaps!
// - Sweeping sunlit light-pastel wind crests + subtle cool cloud shadows!
// =========================================================================

uniform sampler2D macro_wash : filter_linear_mipmap, repeat_enable;

uniform vec3 meadow_cool : source_color = vec3(0.35, 0.73, 0.27);
uniform vec3 meadow_mid : source_color = vec3(0.47, 0.83, 0.30);
uniform vec3 meadow_sun : source_color = vec3(0.67, 0.92, 0.37);
uniform vec3 tip_pastel : source_color = vec3(0.77, 0.96, 0.45);
uniform vec3 fog_color : source_color = vec3(0.54, 0.80, 0.99);

const vec3 SUN_DIR = vec3(0.68, 0.62, 0.38);

uniform float wind_strength = 0.22;
uniform float fade_start = 34.0;
uniform float fade_end = 56.0;

varying vec3 v_col;
varying float v_fog;

void vertex() {
	float tip = clamp(UV.y, 0.0, 1.0);
	float stroke_shade = clamp(UV.x, 0.0, 1.0);

	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float cam_dist = length(inst_world.xz - CAMERA_POSITION_WORLD.xz);
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);
	VERTEX.y *= dist_scale;

	// Flowing Ghibli wind gusts across the dense pastel grass sea
	float wave1 = sin(TIME * 1.65 + inst_world.x * 0.09 + inst_world.z * 0.07);
	float wave2 = sin(TIME * 2.85 + inst_world.x * 0.28 - inst_world.z * 0.22) * 0.30;
	float gust = wave1 * 0.72 + wave2 * 0.28;
	float wind_band = smoothstep(0.50, 0.95, wave1 * 0.5 + 0.5) * 0.28;

	float bend = tip * tip * dist_scale;
	VERTEX.x += gust * wind_strength * bend;
	VERTEX.z += gust * wind_strength * 0.45 * bend;

	// 1:1 world-space pastel color match with terrain beneath
	vec2 wash_rg = texture(macro_wash, inst_world.xz * 0.0095).rg;
	float meadow_t = smoothstep(0.14, 0.86, wash_rg.r * 0.65 + wash_rg.g * 0.35);

	vec2 c_uv = inst_world.xz * 0.0046 + vec2(TIME * 0.006, TIME * 0.003);
	float cloud_lit = smoothstep(0.24, 0.56, texture(macro_wash, c_uv).r);

	vec3 ground_col = mix(meadow_cool, meadow_mid, clamp(meadow_t * 1.45, 0.0, 1.0));
	ground_col = mix(ground_col, meadow_sun, clamp((meadow_t - 0.34) * 1.55, 0.0, 1.0));
	ground_col = mix(ground_col, meadow_sun * 1.06, wind_band * cloud_lit);

	// Root blends seamlessly with ground (ZERO dark gap!), tips glow soft light pastel green!
	vec3 blade_col = mix(ground_col * 0.95, mix(ground_col, tip_pastel, 0.46), smoothstep(0.12, 1.0, tip));

	// Alternating pastel green & light pastel green vertical brushstroke contrast (exact user drawing!)
	float stroke_mult = mix(0.92, 1.09, stroke_shade);

	vec3 cloud_tint = mix(vec3(0.80, 0.93, 1.00), vec3(1.06, 1.03, 0.88), cloud_lit);
	v_col = blade_col * stroke_mult * mix(0.84, 1.04, cloud_lit) * cloud_tint;
	v_fog = clamp((cam_dist - 185.0) / 290.0, 0.0, 0.78);
}

void fragment() {
	ALBEDO = mix(clamp(v_col, vec3(0.0), vec3(0.96)), fog_color, v_fog);
}
