// Banderín de córner: la tela ondea con el viento. UV.x = 0 junto al mástil, 1 en la punta.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec3 color_a : source_color = vec3(1.0, 0.82, 0.1);
uniform vec3 color_b : source_color = vec3(0.9, 0.15, 0.1);
uniform float checks = 0.0;  // 1 = a cuadros
uniform float wind = 1.0;
uniform float phase = 0.0;

void vertex() {
	float u = UV.x;
	float wave = sin(TIME * 6.0 + phase - u * 7.0) * 0.07 + sin(TIME * 9.7 + phase * 1.7 - u * 13.0 + UV.y * 2.0) * 0.022;
	VERTEX.z += wave * u * wind;
	VERTEX.y -= u * u * 0.035 * (1.2 - wind * 0.5);
	VERTEX.x -= (1.0 - cos(wave * 3.0)) * 0.04 * u;
}

void fragment() {
	vec3 c = color_a;
	if (checks > 0.5) {
		vec2 g = floor(UV * vec2(2.0, 2.0));
		c = mod(g.x + g.y, 2.0) < 1.0 ? color_a : color_b;
	}
	ALBEDO = c;
	ROUGHNESS = 0.8;
}
