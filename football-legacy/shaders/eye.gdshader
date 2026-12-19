// Globos oculares: el color de vértice trae R = iris y G = pupila.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 iris_color : source_color = vec3(0.30, 0.18, 0.08);
uniform vec3 sclera_color : source_color = vec3(0.78, 0.75, 0.71);

void fragment() {
	float iris = COLOR.r;
	float pupil = COLOR.g;
	// El borde del iris algo más oscuro (anillo limbal).
	vec3 iris_col = iris_color * mix(0.55, 1.0, smoothstep(0.0, 0.6, iris));
	vec3 col = mix(sclera_color, iris_col, iris);
	col = mix(col, vec3(0.012), pupil);
	// Lo que se ve del globo en las comisuras queda de canto a la cámara y en la sombra de
	// los párpados: se oscurece para que el blanco del ojo no resalte como en un susto.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float lid_shade = mix(0.5, 1.0, smoothstep(0.15, 0.85, facing));
	ALBEDO = col * lid_shade;
	AO = lid_shade;
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
}
