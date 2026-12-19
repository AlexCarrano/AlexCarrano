// Cielo: degradado, sol, nubes, estrellas y, para los estadios abiertos, colinas lejanas.
// Sin TIME: así Godot no tiene que recalcular la luz ambiente del cielo en cada fotograma.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.22, 0.42, 0.72);
uniform vec3 horizon_color : source_color = vec3(0.70, 0.78, 0.88);
uniform vec3 ground_color : source_color = vec3(0.24, 0.25, 0.27);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.95, 0.85);
uniform float sun_size = 0.025;
uniform float sun_glow = 0.35;
uniform float clouds = 0.35;
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cloud_shadow : source_color = vec3(0.72, 0.76, 0.82);
uniform float stars = 0.0;
uniform float hills = 0.0;
uniform vec3 hill_color : source_color = vec3(0.30, 0.38, 0.34);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(5.3, 1.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(-0.02, 0.55, h));
	float sun_amount = 0.0;
	if (LIGHT0_ENABLED) {
		float sd = dot(d, LIGHT0_DIRECTION);
		float disc = smoothstep(cos(sun_size), cos(sun_size * 0.55), sd);
		sun_amount = pow(max(sd, 0.0), 10.0);
		col += sun_tint * (disc * 8.0 + pow(max(sd, 0.0), 40.0) * sun_glow * 2.0 + sun_amount * sun_glow * 0.35);
	}
	if (clouds > 0.0 && h > 0.0) {
		vec2 uv = d.xz / (h + 0.15) * 1.3;
		float c = fbm(uv);
		float cover = smoothstep(1.0 - clouds, 1.0 - clouds + 0.3, c) * smoothstep(0.0, 0.12, h);
		float shade = smoothstep(0.35, 0.75, fbm(uv * 1.8 + 7.0));
		vec3 cc = mix(cloud_color, cloud_shadow, shade) + sun_tint * sun_amount * 0.4;
		col = mix(col, cc, cover * 0.9);
	}
	if (stars > 0.0 && h > 0.02) {
		vec3 q = floor(d * 420.0);
		float r = hash(q.xz + q.y * 17.13);
		float star = step(0.9975, r) * (0.4 + 0.6 * hash(q.zx + 3.1)) * smoothstep(0.05, 0.35, h);
		col += vec3(star) * stars;
	}
	if (hills > 0.0) {
		float az = atan(d.x, d.z);
		float ridge = 0.018 + 0.05 * fbm(vec2(az * 2.2, 0.5)) + 0.02 * fbm(vec2(az * 9.0, 3.5));
		float near_ridge = 0.008 + 0.03 * fbm(vec2(az * 4.0 + 11.0, 2.0));
		vec3 haze = mix(hill_color, horizon_color, 0.55);
		col = mix(col, haze, (1.0 - smoothstep(ridge - 0.002, ridge + 0.002, h)) * hills);
		col = mix(col, hill_color, (1.0 - smoothstep(near_ridge - 0.002, near_ridge + 0.002, h)) * hills);
	}
	col = mix(col, ground_color, smoothstep(0.0, -0.06, h));
	COLOR = col;
}
