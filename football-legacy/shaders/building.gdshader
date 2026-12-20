shader_type spatial;
render_mode diffuse_lambert;

// Edificios de los alrededores. El color de cada edificio llega por vértice (en sRGB, con una
// semilla en el alfa) y las fachadas llevan UV en metros: x a lo largo del muro, y altura.
// Ventanas procedurales; al atardecer y de noche se encienden algunas al azar.

uniform float night = 0.0;
uniform vec3 glass_color : source_color = vec3(0.09, 0.11, 0.14);
uniform vec3 window_light : source_color = vec3(1.0, 0.78, 0.50);
uniform vec2 cell = vec2(3.4, 3.3);

varying vec3 v_tint;
varying float v_wall;
varying float v_seed;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_tint = srgb_to_linear(COLOR.rgb);
	v_wall = abs(NORMAL.y) < 0.5 ? 1.0 : 0.0;
	v_seed = COLOR.a;
}

void fragment() {
	vec2 g = UV / cell;
	vec2 id = floor(g);
	vec2 f = fract(g);
	vec2 fw = max(fwidth(g), vec2(1e-4));
	vec2 lo = smoothstep(vec2(0.2, 0.28) - fw, vec2(0.2, 0.28) + fw, f);
	vec2 hi = 1.0 - smoothstep(vec2(0.8, 0.86) - fw, vec2(0.8, 0.86) + fw, f);
	float win = lo.x * hi.x * lo.y * hi.y;
	// De muy lejos la rejilla se funde en su cobertura media para que no haga muaré.
	float far = smoothstep(0.22, 0.5, max(fw.x, fw.y));
	float ground_floor = step(1.0, id.y);
	win = mix(win, 0.35, far) * v_wall * ground_floor;

	float r = hash(id + vec2(v_seed * 37.0, v_seed * 11.0));
	float lit = step(1.0 - 0.42 * night, r);
	lit = mix(lit, 0.42 * night, far);
	// Algunas plantas con las persianas bajadas: ventana más clara y mate.
	float blind = step(0.8, hash(vec2(id.y, v_seed * 53.0)));

	vec3 glass = mix(glass_color, v_tint * 0.6, blind * 0.5);
	ALBEDO = mix(v_tint, glass, win);
	ROUGHNESS = mix(0.9, mix(0.18, 0.6, blind), win);
	SPECULAR = mix(0.3, 0.6, win);
	vec3 warm = mix(window_light, vec3(0.75, 0.85, 1.0), step(0.75, fract(r * 7.0)));
	EMISSION = warm * win * lit * night * (0.9 + 0.6 * fract(r * 13.0));
}
