// Piel de cuerpo y cara. El color de vértice del modelo trae el matiz de labios,
// ojeras y mejillas; aquí se multiplica por el tono de piel de cada jugador.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 skin_tone : source_color = vec3(0.80, 0.60, 0.45);
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float sheen : hint_range(0.0, 1.0) = 0.25;

void fragment() {
	ALBEDO = skin_tone * COLOR.rgb;
	ROUGHNESS = roughness;
	SPECULAR = 0.42;
	// Luz rasante algo cálida en el contorno: imita la translucidez de la piel.
	RIM = sheen;
	RIM_TINT = 0.65;
}
