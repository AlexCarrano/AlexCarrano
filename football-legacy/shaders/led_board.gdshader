// Vallas publicitarias. El atlas (tools/make_ads.py) trae los anuncios apilados en
// vertical; cada tramo de slot_width metros muestra uno y, en las vallas LED, rotan cada
// `cycle` segundos con una cortina. De cerca se aprecia la rejilla de diodos.
// UV.x = metros a lo largo de la valla, UV.y = 0 arriba .. 1 abajo.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D ads : source_color, filter_linear_mipmap, repeat_enable;
uniform float ad_count = 8.0;
uniform float slot_width = 7.2;
uniform float cycle = 9.0;
uniform float brightness = 1.2;
uniform float led = 1.0;          // 0 = valla impresa: sin brillo propio ni rotación
uniform float offset = 0.0;
uniform float goal_mode = 0.0;    // tras un gol todas las vallas muestran el anuncio 0 parpadeando

void fragment() {
	float s = UV.x + offset;
	float cont = s / slot_width;
	float slot = floor(cont);
	float u = fract(cont);
	float tick = TIME / cycle;
	float k = floor(tick) * step(0.5, led);
	float local = fract(tick);
	// El anuncio 0 es la animación de gol: la rotación normal usa del 1 en adelante.
	float idx = 1.0 + mod(slot + k, ad_count - 1.0);
	float prev = 1.0 + mod(slot + k - 1.0, ad_count - 1.0);
	// Cortina de arriba abajo durante el primer 8 % de cada ciclo.
	float wipe = led > 0.5 ? smoothstep(0.0, 0.08, local) : 1.0;
	float shown = UV.y < wipe ? idx : prev;
	if (goal_mode > 0.5) {
		shown = 0.0;
	}
	vec2 uv = vec2(u, (shown + UV.y) / ad_count);
	vec2 gx = dFdx(vec2(cont, UV.y / ad_count));
	vec2 gy = dFdy(vec2(cont, UV.y / ad_count));
	vec3 c = textureGrad(ads, uv, gx, gy).rgb;
	if (goal_mode > 0.5) {
		c *= 0.75 + 0.25 * step(0.5, fract(TIME * 2.0));
	}
	// Rejilla de diodos: solo de cerca (se apaga cuando la celda baja de unos píxeles).
	vec2 cell = vec2(s * 60.0, UV.y * 60.0);
	float fade = clamp(length(fwidth(cell)) * 0.6, 0.0, 1.0);
	vec2 g = abs(fract(cell) - 0.5);
	float dots = mix(smoothstep(0.5, 0.3, max(g.x, g.y)) * 0.45 + 0.55, 1.0, fade);
	if (led > 0.5) {
		ALBEDO = c * 0.12;
		EMISSION = c * brightness * dots;
		ROUGHNESS = 0.35;
	} else {
		ALBEDO = c;
		ROUGHNESS = 0.7;
	}
}
