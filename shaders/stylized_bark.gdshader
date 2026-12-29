shader_type spatial;
render_mode unshaded, fog_disabled;

// =========================================================================
// TERARIUM v0.9 — SHADED STYLIZED TREE BARK (OAK/PINE + HYTALE BIRCH!)
// - Real warm sun / cool shadow cylindrical shading (NO flat muddy tubes!)
// - Supports both warm cedar/oak bark & pale cream Hytale birch bark!
// =========================================================================

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 bark_tint : source_color = vec3(0.86, 0.74, 0.62);
uniform vec3 fog_color : source_color = vec3(0.54, 0.80, 0.99);
uniform float is_birch = 0.0;

const vec3 SUN_DIR = vec3(0.68, 0.62, 0.38);

varying float v_lit;
varying float v_fog;
varying float v_h;
varying vec2 v_uv;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ndl = dot(wn, normalize(SUN_DIR));
	v_lit = smoothstep(-0.25, 0.45, ndl);
	v_h = clamp(VERTEX.y / 6.0, 0.0, 1.0);
	v_uv = UV;
	float cam_d = length(wp - CAMERA_POSITION_WORLD);
	v_fog = clamp((cam_d - 185.0) / 295.0, 0.0, 0.78);
}

void fragment() {
	vec3 tex = texture(bark_albedo, v_uv).rgb;
	vec3 base_col = tex * bark_tint;

	if (is_birch > 0.5) {
		// Hytale cream-white birch bark with dark horizontal lenticel dashes!
		float band = sin(v_uv.y * 22.0 + sin(v_uv.x * 18.0) * 1.4);
		float dash = smoothstep(0.80, 0.94, band) * smoothstep(0.35, 0.65, tex.r);
		vec3 cream = mix(vec3(0.86, 0.84, 0.78), vec3(0.94, 0.92, 0.86), tex.g);
		base_col = mix(cream, vec3(0.24, 0.22, 0.20), dash * 0.75);
	}

	float root_ao = mix(0.76, 1.02, smoothstep(0.0, 0.55, v_h));
	float shade = mix(0.56, 1.06, v_lit);
	vec3 tint = mix(vec3(0.68, 0.78, 0.96), vec3(1.06, 1.00, 0.88), v_lit);
	vec3 col = clamp(base_col * root_ao * shade * tint, vec3(0.0), vec3(0.92));
	ALBEDO = mix(col, fog_color, v_fog);
}
