// Camiseta: dibujo (liso, rayas, aros, mitades, banda...), mangas, vivos, escudo genérico,
// dorsal y nombre. El modelo trae:
//   UV  = coordenada cilíndrica del torso (u: 0 costado izquierdo, 0,25 pecho, 0,75 espalda)
//   UV2 = posición en reposo: x = UV2.x - 0,5 (positivo = lado izquierdo del jugador),
//         altura = 1,8 - UV2.y (metros)
//   COLOR: R = manga, G = cuello y puños, B = sombra de pliegues
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 primary : source_color = vec3(0.1, 0.3, 0.8);
uniform vec3 secondary : source_color = vec3(1.0);
uniform vec3 sleeve_color : source_color = vec3(0.1, 0.3, 0.8);
uniform float sleeve_follows_pattern = 0.0;
uniform vec3 trim_color : source_color = vec3(1.0);
uniform vec3 number_color : source_color = vec3(1.0);
uniform vec3 outline_color : source_color = vec3(0.0);
uniform float outline_amount : hint_range(0.0, 1.0) = 1.0;
uniform vec3 badge_color : source_color = vec3(1.0);
uniform int pattern = 0;  // 0 liso, 1 rayas, 2 aros, 3 mitades, 4 banda diagonal, 5 rayas finas, 6 cuadros
uniform float stripe_count = 6.0;
uniform float hoop_height = 0.13;
uniform float show_badge = 1.0;
uniform float show_front_number = 1.0;
uniform sampler2D number_tex : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D name_tex : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform float roughness : hint_range(0.0, 1.0) = 0.66;

const vec4 BACK_NUMBER = vec4(-0.135, 1.075, 0.135, 1.295);  // x0, h0, x1, h1
const vec4 BACK_NAME = vec4(-0.150, 1.325, 0.150, 1.375);
const vec4 FRONT_NUMBER = vec4(-0.049, 1.160, 0.049, 1.240);

// Banda antialiasada: 1 cuando |fract(s) - 0,5| > 0,5 - width.
float band(float s, float width) {
	float w = max(fwidth(s), 1e-4);
	return smoothstep(0.5 - width - w, 0.5 - width + w, abs(fract(s) - 0.5));
}

vec2 box_uv(vec4 box, float x, float h, bool from_back) {
	float s = (x - box.x) / (box.z - box.x);
	if (from_back) {
		s = 1.0 - s;
	}
	float t = (box.w - h) / (box.w - box.y);
	return vec2(s, t);
}

bool inside(vec2 st) {
	return st.x >= 0.0 && st.x <= 1.0 && st.y >= 0.0 && st.y <= 1.0;
}

vec3 apply_print(vec3 col, sampler2D tex, vec2 st) {
	if (!inside(st)) {
		return col;
	}
	vec4 p = texture(tex, st);
	col = mix(col, outline_color, p.g * outline_amount);
	return mix(col, number_color, p.r);
}

void fragment() {
	float u = fract(UV.x);
	float x = UV2.x - 0.5;
	float h = 1.8 - UV2.y;
	float sleeve = COLOR.r;
	float trim = COLOR.g;

	float alt = 0.0;  // 1 = color secundario
	if (pattern == 1) {
		alt = 1.0 - band((u - 0.25) * stripe_count, 0.25);
	} else if (pattern == 2) {
		alt = 1.0 - band((h - 0.86) / hoop_height, 0.25);
	} else if (pattern == 3) {
		float w = max(fwidth(x), 1e-4);
		alt = smoothstep(-w, w, x);
	} else if (pattern == 4) {
		float d = (h - 1.17) + x * 1.15;
		float w = max(fwidth(d), 1e-4);
		alt = smoothstep(0.07 + w, 0.07 - w, abs(d));
	} else if (pattern == 5) {
		alt = 1.0 - band((u - 0.25) * stripe_count * 3.0, 0.44);
	} else if (pattern == 6) {
		// Cuadros: dos juegos de franjas cruzados (o exclusivo). Cuadrados de unos 9,5 cm.
		float a = band((u - 0.25) * stripe_count, 0.25);
		float b = band((h - 1.2) / 0.19, 0.25);
		alt = a + b - 2.0 * a * b;
	}
	vec3 col = mix(primary, secondary, alt);
	col = mix(col, sleeve_color, sleeve * (1.0 - sleeve_follows_pattern));

	float torso = 1.0 - smoothstep(0.2, 0.6, sleeve);
	bool back = abs(u - 0.75) < 0.2 && torso > 0.5;
	bool front = abs(u - 0.25) < 0.2 && torso > 0.5;

	// Escudo genérico en el pecho izquierdo.
	if (front && show_badge > 0.5) {
		vec2 p = vec2((x - 0.088) / 0.026, (h - 1.300) / 0.031);
		float shield = step(abs(p.x), 1.0) * step(p.y, 1.0) * step(-1.0 + abs(p.x) * abs(p.x) * 0.9, p.y + 0.0);
		float inner = step(abs(p.x), 0.72) * step(p.y, 0.72) * step(-0.72 + abs(p.x) * abs(p.x) * 1.2, p.y);
		col = mix(col, badge_color, shield);
		col = mix(col, primary, inner * 0.85);
		float bar = inner * step(abs(p.y - 0.15), 0.16);
		col = mix(col, badge_color, bar);
	}
	col = mix(col, trim_color, trim);
	if (back) {
		col = apply_print(col, number_tex, box_uv(BACK_NUMBER, x, h, true));
		col = apply_print(col, name_tex, box_uv(BACK_NAME, x, h, true));
	} else if (front && show_front_number > 0.5) {
		col = apply_print(col, number_tex, box_uv(FRONT_NUMBER, x, h, false));
	}

	float s = COLOR.b - 0.5;
	col *= s < 0.0 ? 1.0 + s * 0.8 : 1.0 + s * 0.16;
	if (!FRONT_FACING) {
		col *= 0.28;
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	SPECULAR = 0.34;
}
