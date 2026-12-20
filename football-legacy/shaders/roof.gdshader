shader_type spatial;
render_mode diffuse_lambert;

// Chapa grecada de las cubiertas, vista desde arriba (planos de presentación y menú).
// UV en metros: x a lo largo del frente de la tribuna, y desde el borde hacia atrás.

uniform vec3 roof_color : source_color = vec3(0.4, 0.41, 0.43);
uniform float rib = 0.9;
uniform float panel = 7.5;
uniform float skylight = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 g = vec2(UV.x / rib, UV.y / panel);
	vec2 fw = max(fwidth(g), vec2(1e-4));
	float fx = fract(g.x);
	// Nervio: franja estrecha más clara con su sombra a un lado.
	float ridge = smoothstep(0.0, 0.06 + fw.x, fx) * (1.0 - smoothstep(0.16 - fw.x, 0.24 + fw.x, fx));
	float shade = smoothstep(0.24 - fw.x, 0.28 + fw.x, fx) * (1.0 - smoothstep(0.36 - fw.x, 0.44 + fw.x, fx));
	float far_x = smoothstep(0.25, 0.55, fw.x);
	ridge = mix(ridge, 0.2, far_x);
	shade = mix(shade, 0.14, far_x);
	// Juntas entre paneles a lo largo de la pendiente.
	float fy = abs(fract(g.y) - 0.5) * 2.0;
	float joint = smoothstep(1.0 - 0.025 - fw.y * 1.5, 1.0, fy) * (1.0 - smoothstep(0.08, 0.2, fw.y));
	// Cada panel con un tono algo distinto y una franja de lucernarios translúcidos.
	vec2 pid = floor(vec2(UV.x / (rib * 6.0), g.y));
	float tone = 1.0 + (hash(pid) - 0.5) * 0.14;
	float band = step(1.0, g.y) * step(g.y, 2.0) * step(0.62, fract(UV.x / (rib * 12.0))) * skylight;
	vec3 c = roof_color * tone;
	c *= 1.0 + 0.16 * ridge - 0.28 * shade - 0.35 * joint;
	c = mix(c, roof_color * vec3(0.78, 0.9, 0.98), band * 0.85);
	ALBEDO = c;
	ROUGHNESS = mix(0.78, 0.6, band);
	SPECULAR = 0.3;
}
