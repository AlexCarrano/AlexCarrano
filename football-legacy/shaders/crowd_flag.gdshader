shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

// Banderas que la afición agita en la grada. El quad está subdividido; el borde izquierdo
// (u = 0) va sujeto al mástil y el resto ondea. INSTANCE_CUSTOM: x fase, y ritmo,
// z = 1 si el mástil se agita a un lado y a otro (bandera en la mano), w equipo (0/1).

uniform sampler2D flag_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float excite = 0.0;     // tras un gol del equipo se agitan más
uniform float night = 0.0;      // de noche, un poco más apagadas (como el público)

varying float fold;

void vertex() {
	float u = UV.x;
	float phase = INSTANCE_CUSTOM.x * 6.2832;
	float rate = 1.6 + INSTANCE_CUSTOM.y * 1.2 + excite * 1.4;
	float t = TIME * rate + phase;
	// Bandera en la mano: el mástil se balancea de lado a lado.
	float sway = sin(TIME * (1.1 + INSTANCE_CUSTOM.y * 0.6 + excite) + phase) * (0.25 + excite * 0.35) * INSTANCE_CUSTOM.z;
	VERTEX.x += sway * (VERTEX.y + 0.5) * 0.35;
	float amp = (0.10 + excite * 0.06) * u;
	float wave = sin(t - u * 5.5) + 0.35 * sin(t * 1.7 - u * 9.0 + UV.y * 2.5);
	VERTEX.z += wave * amp;
	VERTEX.y -= u * u * 0.08;  // la punta cae un poco
	fold = cos(t - u * 5.5) * u;
}

void fragment() {
	vec3 c = texture(flag_tex, UV).rgb;
	ALBEDO = c * (0.88 + 0.16 * fold) * (1.0 - 0.25 * night);
	ROUGHNESS = 0.95;
}
