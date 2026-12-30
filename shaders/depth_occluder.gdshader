shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_always;

// Pure chroma-key magenta depth occluder immune to distance fog & lighting!
void fragment() {
	ALBEDO = vec3(1.0, 0.0, 1.0);
}
