// Césped del campo: patrones de segado, matices, desgaste y marcas reglamentarias.
// Las líneas se calculan por distancia (sin mallas), así salen nítidas de cerca y no
// parpadean de lejos. El claro/oscuro del segado depende de hacia dónde se mire, como
// en un césped real: las hierbas tumbadas en la dirección de la vista se ven más claras.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform vec3 grass_color : source_color = vec3(0.11, 0.25, 0.07);
uniform float grass_saturation = 0.72;
uniform float grass_brightness = 0.93;
uniform vec3 line_color : source_color = vec3(0.80, 0.81, 0.78);
uniform vec2 half_size = vec2(52.5, 34.0);
uniform float line_width = 0.12;
// 0 franjas transversales, 1 cuadros, 2 franjas longitudinales, 3 diagonales, 4 anillos
uniform int mow_pattern = 0;
uniform float stripe_width = 5.25;
uniform float stripe_contrast = 0.13;
uniform float wear = 0.25;
uniform vec3 wear_color : source_color = vec3(0.30, 0.27, 0.15);
uniform float grass_extent = 8.0;      // metros de césped más allá de las líneas
uniform vec3 apron_color : source_color = vec3(0.10, 0.19, 0.08);
uniform float track = 0.0;             // 1 = pista de atletismo alrededor del campo
uniform vec3 track_color : source_color = vec3(0.42, 0.13, 0.09);
uniform float tech_areas = 1.0;        // áreas técnicas de los banquillos (lado +z)

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return v;
}

// Distancia al contorno de un rectángulo de centro c y semiejes h.
float rect_outline(vec2 p, vec2 c, vec2 h) {
	vec2 d = abs(p - c) - h;
	return abs(length(max(d, 0.0)) + min(max(d.x, d.y), 0.0));
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

// Distancia a la marca más cercana (0 en el centro de la línea). Los puntos se tratan como
// discos rellenos: su "distancia" es la que deja dentro todo el círculo de 15 cm.
float markings(vec2 p) {
	vec2 hs = half_size;
	float hw = line_width * 0.5;
	float d = rect_outline(p, vec2(0.0), hs);
	d = min(d, segment(p, vec2(0.0, -hs.y), vec2(0.0, hs.y)));
	d = min(d, abs(length(p) - 9.15));
	d = min(d, max(length(p) - 0.15 + hw, 0.0));
	vec2 q = vec2(abs(p.x), p.y);
	d = min(d, rect_outline(q, vec2(hs.x - 8.25, 0.0), vec2(8.25, 20.16)));
	d = min(d, rect_outline(q, vec2(hs.x - 2.75, 0.0), vec2(2.75, 9.16)));
	vec2 spot = vec2(hs.x - 11.0, 0.0);
	d = min(d, max(length(q - spot) - 0.15 + hw, 0.0));
	if (q.x < hs.x - 16.5) {
		d = min(d, abs(length(q - spot) - 9.15));
	}
	vec2 a = abs(p);
	if (a.x < hs.x && a.y < hs.y) {
		d = min(d, abs(length(a - hs) - 1.0));
	}
	// Marcas de 9,15 m junto a los córners (fuera del campo, en la línea de meta y en la banda).
	d = min(d, segment(a, vec2(hs.x + 0.3, hs.y - 9.15), vec2(hs.x + 0.6, hs.y - 9.15)));
	d = min(d, segment(a, vec2(hs.x - 9.15, hs.y + 0.3), vec2(hs.x - 9.15, hs.y + 0.6)));
	if (tech_areas > 0.5 && p.y > 0.0) {
		// Áreas técnicas: discontinuas, a 1 m de los banquillos y hasta 1 m de la banda.
		float inner = abs(abs(p.x) - 8.0);
		float dash = step(0.5, fract(p.y * 1.4));
		if (p.y > hs.y + 1.0 && p.y < hs.y + 5.2 && dash > 0.5) {
			d = min(d, min(abs(abs(p.x) - 3.0), inner));
		}
		if (abs(p.x) > 3.0 && abs(p.x) < 8.0 && fract(p.x * 1.4) > 0.5) {
			d = min(d, abs(p.y - (hs.y + 1.0)));
		}
	}
	return d;
}

// Patrón de segado: devuelve -1..1 (oscuro..claro) según la franja y la dirección de vista.
float mow(vec2 p, vec2 fwd) {
	float w = stripe_width;
	if (mow_pattern == 1) {
		float sx = mod(floor((p.x + half_size.x) / w), 2.0) * 2.0 - 1.0;
		float sz = mod(floor((p.y + half_size.y) / (w * 1.3)), 2.0) * 2.0 - 1.0;
		float vx = sx * (0.4 + 0.6 * fwd.y);
		float vz = sz * (0.4 + 0.6 * fwd.x);
		return 0.55 * vx + 0.55 * vz;
	} else if (mow_pattern == 2) {
		float s = mod(floor((p.y + half_size.y) / (w * 1.2)), 2.0) * 2.0 - 1.0;
		return s * (0.65 + 0.35 * fwd.x);
	} else if (mow_pattern == 3) {
		float u = (p.x + p.y) * 0.70711;
		float s = mod(floor(u / w), 2.0) * 2.0 - 1.0;
		return s * (0.4 + 0.6 * dot(fwd, vec2(0.70711, -0.70711)));
	} else if (mow_pattern == 4) {
		float r = length(p);
		float s = mod(floor(r / w), 2.0) * 2.0 - 1.0;
		vec2 tangent = r > 0.01 ? vec2(-p.y, p.x) / r : vec2(1.0, 0.0);
		return s * (0.45 + 0.55 * abs(dot(fwd, tangent)));
	}
	float s = mod(floor((p.x + half_size.x) / w), 2.0) * 2.0 - 1.0;
	return s * (0.4 + 0.6 * fwd.y);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec2 to_frag = p - cam.xz;
	vec2 fwd = length(to_frag) > 0.01 ? normalize(to_frag) : vec2(0.0, -1.0);
	// Tamaño de un píxel en metros: el detalle fino se apaga con la distancia.
	float px = length(fwidth(p));

	float big = fbm(p * 0.09);
	float mid = vnoise(p * 1.7);
	float fine = mix(hash(floor(p * 40.0)), 0.5, clamp(px * 30.0, 0.0, 1.0));
	vec3 col = grass_color * (0.92 + 0.14 * big + 0.08 * (mid - 0.5) + 0.07 * (fine - 0.5));
	// Verde algo apagado: así destacan las camisetas sobre el césped.
	col = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, grass_saturation) * grass_brightness;

	vec2 hs = half_size;
	vec2 a = abs(p);
	bool in_grass;
	float track_d = -1.0;
	if (track > 0.5) {
		float qx = max(a.x - 42.195, 0.0);
		track_d = length(vec2(qx, p.y)) - 36.5;
		in_grass = track_d < 0.0;
	} else {
		in_grass = a.x < hs.x + grass_extent && a.y < hs.y + grass_extent;
	}

	if (in_grass) {
		col *= 1.0 + stripe_contrast * mow(p, fwd);
		// Desgaste: bocas de gol, punto de penalti y círculo central.
		float goal_mouth = exp(-(pow(a.x - (hs.x - 4.0), 2.0) / 22.0 + p.y * p.y / 14.0));
		float spot = exp(-(pow(a.x - (hs.x - 11.0), 2.0) + p.y * p.y) / 2.5);
		float centre = exp(-(p.x * p.x / 30.0 + p.y * p.y / 60.0)) * 0.45;
		float worn = wear * (goal_mouth + spot * 0.6 + centre) * (0.55 + 0.9 * fbm(p * 0.8 + 3.0));
		col = mix(col, wear_color, clamp(worn, 0.0, 0.85));
	} else if (track > 0.5 && track_d < 9.76) {
		col = track_color * (0.9 + 0.15 * mid + 0.05 * (fine - 0.5));
		// Calles de 1,22 m con línea blanca de 5 cm.
		float lane = abs(fract(track_d / 1.22 + 0.5) - 0.5) * 1.22;
		float lw = 0.025 + px * 0.5;
		col = mix(col, vec3(0.92), (1.0 - smoothstep(lw - px, lw + px, lane)) * 0.9);
	} else {
		col = apron_color * (0.9 + 0.15 * big + 0.06 * (mid - 0.5));
	}

	float d = markings(p);
	float hw = line_width * 0.5;
	float fw = max(fwidth(d), 1e-4);
	// De lejos la línea mide menos de un píxel: se dibuja de un píxel con la intensidad
	// repartida, así no se rompe en trazos.
	float hw_eff = max(hw, fw * 0.75);
	float paint = (1.0 - smoothstep(hw_eff - fw * 0.5, hw_eff + fw * 0.5, d)) * (hw / hw_eff);
	// La pintura sobre la hierba no es uniforme.
	paint *= 0.88 + 0.12 * mid;
	col = mix(col, line_color, paint);

	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.6, paint);
	SPECULAR = 0.25;
}
