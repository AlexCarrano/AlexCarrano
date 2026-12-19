shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Sombras pintadas sobre el césped (ver GroundShadows): una mancha redonda de contacto bajo
// los pies o una estela alargada desde los pies en dirección contraria a un foco.
// INSTANCE_CUSTOM: x = opacidad, y = tipo (0 mancha, 1 estela).

uniform vec3 shadow_color : source_color = vec3(0.0, 0.02, 0.0);

varying vec2 local;
varying vec2 data;

void vertex() {
	local = VERTEX.xz;  // de -0.5 a 0.5 en el plano del quad
	data = INSTANCE_CUSTOM.xy;
}

void fragment() {
	float a;
	if (data.y < 0.5) {
		// Más oscura en el centro y difuminada hacia el borde.
		float r = length(local) * 2.0;
		a = 1.0 - smoothstep(0.2, 1.0, r);
	} else {
		// u: 0 en los pies, 1 en la punta (la cabeza). Más estrecha en los pies (las piernas),
		// más ancha en el tronco, y cada vez más difusa hacia la punta, como la penumbra real.
		float u = local.x + 0.5;
		float v = abs(local.y) * 2.0;
		float width = mix(0.5, 1.0, smoothstep(0.0, 0.4, u)) * mix(1.0, 0.7, smoothstep(0.8, 1.0, u));
		float soft = mix(0.35, 0.9, u);
		a = (1.0 - smoothstep(width * (1.0 - soft), width, v));
		a *= smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.72, 1.0, u)) * mix(1.0, 0.55, u);
	}
	ALBEDO = shadow_color;
	ALPHA = clamp(a * data.x, 0.0, 1.0);
}
