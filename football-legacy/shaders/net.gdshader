// Red de la portería: la malla de hilos se dibuja aquí (no hay un polígono por hilo) y la tela
// se comba hacia fuera alrededor de donde entra el balón. De lejos los hilos se funden en una
// trama semitransparente para que no titilen.
// UV = metros sobre el paño; UV2.x = 0 en los bordes atados al marco, 1 en el centro del paño.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_burley, specular_disabled;

uniform vec3 net_color : source_color = vec3(0.96, 0.96, 0.95);
uniform float cell = 0.12;
uniform float thread = 0.014;
uniform vec3 bulge_center = vec3(0.0, -100.0, 0.0);
uniform float bulge = 0.0;
uniform float bulge_radius = 1.15;

void vertex() {
	float d2 = dot(VERTEX - bulge_center, VERTEX - bulge_center);
	float f = exp(-d2 / (bulge_radius * bulge_radius));
	// La red se abomba un poco hacia fuera (el techo cuelga por su peso) y se comba con el
	// balón; los bordes atados al marco no se mueven.
	float billow = NORMAL.y > 0.9 ? -0.08 : 0.05;
	VERTEX += NORMAL * (bulge * f + billow) * UV2.x;
}

void fragment() {
	vec2 q = UV / cell;
	q = vec2(q.x + q.y, q.x - q.y) * 0.70710678;  // malla en rombo
	vec2 g = abs(fract(q) - 0.5);
	float d = (0.5 - max(g.x, g.y)) * cell;
	float px = max(length(fwidth(q)) * cell * 0.70710678, 1e-5);
	// Hilo de al menos un píxel, con la intensidad rebajada en proporción, para que la malla se
	// siga viendo de cerca y a media distancia; sólo cuando las celdas ocupan un par de píxeles
	// se funde en la trama media (si no, titilaría).
	float half_t = thread * 0.5;
	float hw = max(half_t, px * 0.6);
	float line = (1.0 - smoothstep(hw - px * 0.5, hw + px * 0.5, d)) * (half_t / hw);
	float coverage = clamp(2.0 * thread / cell, 0.0, 1.0);
	float fade = smoothstep(0.2, 0.45, px / cell);
	ALBEDO = net_color;
	ALPHA = clamp(mix(line, coverage, fade), 0.0, 1.0) * 0.95;
	ROUGHNESS = 0.9;
}
