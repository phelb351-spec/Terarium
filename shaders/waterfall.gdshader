shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;

uniform vec3 water_top : source_color = vec3(0.46, 0.84, 1.0);
uniform vec3 water_mid : source_color = vec3(0.26, 0.69, 0.96);
uniform vec3 foam_col : source_color = vec3(0.97, 0.99, 1.0);
uniform float speed = 1.6;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	float wobble = sin(UV.x * 12.0 + UV.y * 8.0 - TIME * 7.0) * 0.07;
	VERTEX += NORMAL * wobble * sin(UV.y * 3.14159);
}

void fragment() {
	// Vertical cascading foam streaks (Print 1 waterfall!)
	vec2 streak_uv = vec2(UV.x * 7.5, UV.y * 2.2 - TIME * speed);
	float n1 = noise(streak_uv);
	float n2 = noise(vec2(UV.x * 15.0 + 3.1, UV.y * 4.5 - TIME * speed * 1.45));
	float streaks = smoothstep(0.48, 0.72, n1 * 0.65 + n2 * 0.35);

	// Bright foam at lip (top) and heavy mist splash at bottom
	float top_foam = 1.0 - smoothstep(0.0, 0.16, UV.y);
	float bottom_foam = smoothstep(0.70, 0.98, UV.y);
	float side_foam = 1.0 - smoothstep(0.0, 0.14, min(UV.x, 1.0 - UV.x));

	float foam = clamp(streaks * 0.75 + top_foam * 0.9 + bottom_foam * 1.0 + side_foam * 0.55, 0.0, 1.0);
	vec3 base = mix(water_top, water_mid, UV.y);
	ALBEDO = mix(base, foam_col, foam);
	ALPHA = clamp(0.84 + foam * 0.16, 0.0, 1.0);
}
