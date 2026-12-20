// Pelo, cejas y barba. El canal R del color de vértice es la cobertura: vale 0,5 justo
// en el nacimiento del pelo y sube hasta 1 dentro, así el borde se funde con la piel.
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 hair_color : source_color = vec3(0.08, 0.06, 0.05);
uniform float density : hint_range(0.0, 1.0) = 1.0;
uniform float softness : hint_range(0.05, 1.0) = 0.7;
uniform float roughness : hint_range(0.0, 1.0) = 0.62;

void fragment() {
	float edge = smoothstep(0.5 - softness * 0.5, 0.5 + softness * 0.5, COLOR.r);
	// La cara interior (melena vista desde dentro) más oscura.
	ALBEDO = hair_color * (FRONT_FACING ? 1.0 : 0.55);
	ALPHA = edge * density;
	ROUGHNESS = roughness;
	// Brillo contenido: con más, el pelo oscuro y la barba se ven grises al sol.
	SPECULAR = 0.2;
	RIM = 0.12;
	RIM_TINT = 0.4;
}
