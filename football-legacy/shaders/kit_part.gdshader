// Pantalón, medias, guantes y botas. El color de vértice trae las máscaras de cada prenda:
//   pantalón: R = franja lateral, G = vivo del bajo, B = sombra de pliegues
//   medias:   R = raya fina, G = banda superior, B = sombra de pliegues
//   guantes:  R = palma, G = puño
//   botas:    G = suela, B = cordones (b_is_shade = 0)
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.1);
uniform vec3 r_color : source_color = vec3(1.0);
uniform vec3 g_color : source_color = vec3(1.0);
uniform vec3 b_color : source_color = vec3(1.0);
uniform float b_is_shade = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.78;
uniform float specular : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	vec3 col = base_color;
	col = mix(col, r_color, COLOR.r);
	col = mix(col, g_color, COLOR.g);
	if (b_is_shade > 0.5) {
		float s = COLOR.b - 0.5;
		col *= s < 0.0 ? 1.0 + s * 0.75 : 1.0 + s * 0.18;
	} else {
		col = mix(col, b_color, COLOR.b);
	}
	if (!FRONT_FACING) {
		col *= 0.28;
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
