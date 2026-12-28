shader_type spatial;
render_mode cull_front, unshaded;

uniform vec3 outline_color : source_color = vec3(0.06, 0.06, 0.11);
uniform float outline_width = 0.045;

void vertex() {
	// Crisp ink pixel-art silhouette outline around every 3D enemy part!
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	ALBEDO = outline_color;
}
