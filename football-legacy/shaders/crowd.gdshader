// Público: cada espectador es un cuadrado mirando al campo y aquí se dibuja su silueta
// (cabeza, pelo o gorra, torso con la ropa, brazos y bufanda). Se pone de pie, salta y
// levanta los brazos según la emoción de su afición (excite_home / excite_away).
// Datos por instancia: COLOR = ropa; INSTANCE_CUSTOM = (fase, afición 0 local / 1
// visitante / 0,5 neutral, tono de piel, variante de pelo y accesorios).
shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_back;

uniform float excite_home = 0.0;
uniform float excite_away = 0.0;
uniform float figure_height = 1.7;
uniform float figure_width = 0.62;

varying vec3 v_shirt;
varying vec4 v_custom;
varying float v_arms;
varying float v_scarf;
varying float v_stand;

float h1(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453);
}

void vertex() {
	v_shirt = COLOR.rgb;
	v_custom = INSTANCE_CUSTOM;
	float phase = INSTANCE_CUSTOM.r;
	float team = INSTANCE_CUSTOM.g;
	float e = team < 0.25 ? excite_home : (team > 0.75 ? excite_away : 0.45 * max(excite_home, excite_away));
	float personal = h1(phase * 91.7);
	float stand = smoothstep(0.25, 0.6, e - personal * 0.3);
	// Sin que pase nada, alguno se levanta un rato.
	float idle = step(0.975, h1(floor(TIME / 6.0 + phase * 13.0) + phase * 7.0));
	stand = max(stand, idle);
	float jump = max(0.0, sin(TIME * 7.0 + phase * 40.0)) * smoothstep(0.7, 1.0, e - personal * 0.15);
	VERTEX.y += (stand * 0.36 + jump * 0.17) / figure_height;
	VERTEX.x += sin(TIME * 0.9 + phase * 23.0) * 0.012 / figure_width;
	v_stand = stand;
	v_arms = smoothstep(0.6, 0.95, e - personal * 0.25);
	v_scarf = step(0.7, h1(phase * 17.3)) * v_arms;
}

float capsule(vec2 p, vec2 a, vec2 b, float r) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - r;
}

float rounded_box(vec2 p, vec2 c, vec2 h, float r) {
	vec2 d = abs(p - c) - h + r;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

void fragment() {
	vec2 m = vec2((UV.x - 0.5) * figure_width, (1.0 - UV.y) * figure_height);
	float px = max(fwidth(m.y), 1e-4);
	float variant = v_custom.a;
	float sway = (v_custom.r - 0.5) * 0.03;

	vec2 head_c = vec2(sway, 1.12);
	float head = length((m - head_c) * vec2(1.0, 0.88)) - 0.1;
	float neck = rounded_box(m, vec2(sway * 0.5, 0.99), vec2(0.045, 0.06), 0.02);
	float taper = 0.155 + 0.04 * smoothstep(0.55, 0.9, m.y);
	float torso = rounded_box(m, vec2(0.0, 0.66), vec2(taper, 0.3), 0.07);
	float legs = rounded_box(m, vec2(0.0, 0.18), vec2(0.15, 0.24), 0.05);

	vec2 hand_down = vec2(0.215, 0.52);
	vec2 hand_up = vec2(0.24 + 0.04 * sin(TIME * 3.0 + v_custom.r * 30.0) * v_arms, 1.5);
	vec2 hand = mix(hand_down, hand_up, v_arms);
	vec2 shoulder = vec2(0.17, 0.9);
	vec2 pm = vec2(abs(m.x), m.y);
	float arm = capsule(pm, shoulder, hand, 0.048);
	float palm = length(pm - hand) - 0.045;

	float scarf = 1e3;
	if (v_scarf > 0.5) {
		scarf = rounded_box(m, vec2(0.0, hand.y - 0.02), vec2(hand.x + 0.03, 0.055), 0.01);
	}

	float body = min(min(torso, legs), min(neck, arm));
	float fig = min(min(body, head), min(palm, scarf));
	// De lejos: silueta simple y algo engordada para que no titile.
	float far = smoothstep(0.035, 0.07, px);
	float blob = rounded_box(m, vec2(0.0, 0.7), vec2(0.2, 0.5), 0.12);
	fig = mix(fig - px * 0.6, blob, far);
	if (fig > 0.0) {
		discard;
	}

	float tone = v_custom.b;
	vec3 skin = mix(mix(vec3(0.74, 0.56, 0.45), vec3(0.55, 0.38, 0.27), smoothstep(0.0, 0.6, tone)),
		vec3(0.26, 0.17, 0.12), smoothstep(0.55, 1.0, tone));
	float hv = fract(variant * 7.0);
	vec3 hair = hv < 0.45 ? vec3(0.05, 0.04, 0.035) : (hv < 0.7 ? vec3(0.22, 0.14, 0.08) : (hv < 0.85 ? vec3(0.55, 0.42, 0.25) : vec3(0.6, 0.6, 0.58)));
	// La ropa se guarda con su color «de catálogo»; como albedo va algo más apagada.
	vec3 shirt = v_shirt * 0.7;
	vec3 trousers = mix(vec3(0.08, 0.09, 0.14), vec3(0.25, 0.24, 0.22), step(0.6, fract(variant * 13.0)));

	vec3 col = shirt;
	if (head < 0.0) {
		col = skin;
		// Pelo por arriba y por detrás; algunos llevan gorra del color de su ropa.
		float top = m.y - head_c.y;
		bool cap = variant > 0.88;
		if (cap && top > 0.015) {
			col = shirt * 0.9;
		} else if (top > 0.035 - 0.03 * step(0.5, fract(variant * 3.0))) {
			col = hair;
		}
	} else if (palm < 0.0 && v_arms > 0.3) {
		col = skin;
	} else if (scarf < 0.0) {
		float band = step(0.5, fract(m.x * 9.0));
		col = mix(shirt, vec3(0.95), band * 0.85);
	} else if (neck < 0.0 && torso > 0.0) {
		col = skin * 0.85;
	} else if (legs < 0.0 && torso > 0.0) {
		col = trousers;
	} else if (arm < 0.0 && torso > 0.0) {
		col = shirt * 0.82;
	}
	// Volumen sencillo: más oscuro hacia los bordes del torso y abajo.
	col *= mix(1.0, 0.82 + 0.18 * smoothstep(-0.08, -0.01, -abs(m.x)), 1.0 - far);
	col *= 0.85 + 0.15 * smoothstep(0.2, 1.0, m.y);
	if (far > 0.99) {
		col = mix(shirt, skin, 0.18);
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
