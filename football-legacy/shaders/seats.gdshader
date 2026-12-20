// Gradas: huellas (con pasillo de hormigón y asientos) y contrahuellas (respaldos). Los
// asientos se dibujan aquí, no son geometría. De lejos el dibujo se funde en su color medio.
// Atributos: UV.x = metros a lo largo de la fila, UV.y = 0..1 en la huella (de delante a
// atrás) o 1..2 en la contrahuella (de abajo arriba); UV2.x = posición a lo largo del
// borde de la grada (para que los pasillos queden alineados entre filas), UV2.y = fila;
// COLOR.r = 1 huella, 0 contrahuella; COLOR.g = metros de fila por metro de borde / 4
// (en las curvas las filas de atrás son más largas y los pasillos no deben ensancharse).
// StandGeometry.in_aisle repite esta regla para no sentar a nadie en los pasillos.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 seat_a : source_color = vec3(0.12, 0.28, 0.62);
uniform vec3 seat_b : source_color = vec3(0.88, 0.88, 0.90);
uniform vec3 seat_c : source_color = vec3(0.12, 0.28, 0.62);
// 0 un color, 1 mezcla al azar de los tres, 2 filas alternas, 3 bloques entre pasillos
uniform int seat_pattern = 0;
uniform vec3 concrete : source_color = vec3(0.56, 0.56, 0.54);
uniform float seat_pitch = 0.55;
uniform float aisle_period = 16.0;
uniform float aisle_width = 1.2;
uniform float vomitory_row = -10.0;  // primera fila de las bocas de acceso (negativa = sin bocas)
uniform float terrace = 0.0;          // 1 = grada de pie (sin asientos, con barreras)

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 seat_color(float seat_id, float row, float aisle_id) {
	if (seat_pattern == 1) {
		float h = hash(vec2(seat_id, row + aisle_id * 31.0));
		return h < 0.45 ? seat_a : (h < 0.8 ? seat_b : seat_c);
	} else if (seat_pattern == 2) {
		return mod(row, 2.0) < 1.0 ? seat_a : seat_b;
	} else if (seat_pattern == 3) {
		float m = mod(aisle_id, 3.0);
		return m < 1.0 ? seat_a : (m < 2.0 ? seat_b : seat_c);
	}
	return seat_a;
}

void fragment() {
	float s = UV.x;
	float v = UV.y;
	float t = UV2.x;
	float row = floor(UV2.y);
	bool tread = COLOR.r > 0.5;
	float px = max(fwidth(s), 1e-4);

	float scale = max(COLOR.g * 4.0, 0.25);
	float half_p = aisle_period * 0.5;
	// Distancia (en metros de esta fila) al eje del pasillo más cercano.
	float from_aisle = abs(mod(t + half_p, aisle_period) - half_p) * scale;
	float nearest_aisle = floor((t + half_p) / aisle_period);
	float aisle_id = floor(t / aisle_period);  // bloque de asientos entre dos pasillos
	bool aisle = from_aisle < aisle_width * 0.5;
	// Bocas de acceso: tres filas oscuras en uno de cada dos pasillos.
	bool vomitory = vomitory_row >= 0.0 && row >= vomitory_row && row < vomitory_row + 3.0
		&& mod(nearest_aisle, 2.0) < 1.0 && from_aisle < 1.9;

	float seat_id = floor(s / seat_pitch);
	float u = fract(s / seat_pitch);
	// Hueco entre asientos; de lejos se sustituye por la media para que no vibre.
	float gap_aa = clamp(px / seat_pitch * 2.5, 0.0, 1.0);
	float seat_mask = mix(smoothstep(0.03, 0.09, u) * (1.0 - smoothstep(0.85, 0.91, u)), 0.8, gap_aa);
	vec3 sc = seat_color(seat_id, row, aisle_id) * (0.9 + 0.12 * hash(vec2(seat_id, row)));

	vec3 col;
	if (vomitory) {
		col = vec3(0.035, 0.035, 0.04);
	} else if (aisle) {
		col = concrete * 0.95;
		if (tread) {
			float nosing = 1.0 - smoothstep(0.0, 0.09, v);
			col = mix(col, vec3(0.86, 0.78, 0.25), nosing * 0.7);
		} else {
			col *= 0.8;
		}
	} else if (terrace > 0.5) {
		col = concrete * (tread ? 1.0 : 0.78);
		// Barrera antiavalanchas cada cuatro filas: franja clara en la contrahuella.
		if (!tread && mod(row, 4.0) < 1.0) {
			col = mix(col, vec3(0.75, 0.76, 0.78), smoothstep(0.55, 0.6, fract(v)) * (1.0 - smoothstep(0.8, 0.85, fract(v))));
		}
	} else if (tread) {
		float pan = smoothstep(0.42, 0.47, v) * (1.0 - smoothstep(0.93, 0.98, v));
		col = mix(concrete, sc * 0.8, pan * seat_mask);
	} else {
		float h = fract(v);
		float back = smoothstep(0.12, 0.18, h) * seat_mask;
		col = mix(concrete * 0.6, sc, back);
	}
	ALBEDO = col;
	ROUGHNESS = 0.78;
	SPECULAR = 0.3;
}
