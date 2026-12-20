shader_type spatial;

// Oro pulido del trofeo. Además de la luz de la escena, refleja un «estudio» imaginario
// (degradado vertical, una franja clara a la altura del horizonte y luz cenital) que se
// calcula desde la cámara: así brilla igual de día que de noche, cuando el cielo real es negro
// y no tendría nada que reflejar.

uniform vec3 gold : source_color = vec3(1.0, 0.77, 0.34);
uniform float roughness_value = 0.22;
uniform float studio = 0.5;  // fuerza del reflejo propio (más de noche)

void fragment() {
	ALBEDO = gold;
	METALLIC = 1.0;
	ROUGHNESS = roughness_value;
	vec3 r = reflect(-VIEW, NORMAL);
	float floor_dark = mix(0.2, 0.42, smoothstep(-0.9, -0.05, r.y));
	float horizon = exp(-pow((r.y - 0.12) * 5.5, 2.0)) * 0.9;
	float top = smoothstep(0.45, 0.95, r.y) * 1.3;
	float side = exp(-pow((r.x - 0.55) * 4.0, 2.0)) * smoothstep(-0.2, 0.4, r.y) * 0.6;
	float env = floor_dark + horizon + top + side;
	EMISSION = gold * env * studio;
}
