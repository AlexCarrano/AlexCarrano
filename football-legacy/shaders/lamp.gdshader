// Paneles de focos: una rejilla de lámparas que se encienden de noche (o al atardecer).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec2 grid = vec2(6.0, 4.0);
uniform float lamps_on = 0.0;
uniform float energy = 6.0;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.97, 0.9);

void fragment() {
	vec2 g = fract(UV * grid) - 0.5;
	float lamp = 1.0 - smoothstep(0.30, 0.38, length(g));
	ALBEDO = mix(vec3(0.12, 0.12, 0.13), vec3(0.78, 0.78, 0.74), lamp);
	EMISSION = lamp_color * lamp * energy * lamps_on;
	ROUGHNESS = 0.4;
}
