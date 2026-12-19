// Chispa alargada: un trazo de luz en la dirección en que vuela. La partícula lleva su eje Y
// alineado con la velocidad (particle_flag_align_y); el trazo gira sobre ese eje para mirar
// siempre a la cámara y se acorta a medida que la chispa pierde fuerza.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float shrink = 0.6;  // parte del largo que pierde al final de su vida

void vertex() {
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[1].xyz * (1.0 - shrink * INSTANCE_CUSTOM.y);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - pos;
	vec3 c = cross(axis, to_cam);
	vec3 side = c / max(length(c), 1e-5) * length(MODEL_MATRIX[0].xyz);
	vec3 n = normalize(to_cam);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(axis, 0.0), vec4(n, 0.0), vec4(pos, 1.0));
}

void fragment() {
	// Más brillante en el centro del trazo y en la cabeza (la punta que va delante).
	vec2 d = UV * 2.0 - 1.0;
	float across = 1.0 - abs(d.x);
	float along = 1.0 - abs(d.y);
	float glow = across * across * along * mix(0.55, 1.0, 1.0 - UV.y);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), across * across * across * 0.35);
	ALPHA = clamp(glow * 1.6, 0.0, 1.0) * COLOR.a;
}
