// Le chemin d'une pierre qui dévale : la chair tremble et des gravats roulent devant elle,
// entre deux bords de braise. UV : en travers, de 0 à 1, et en mètres depuis la pierre.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://scripts/effets_zone/annonces/annonce.gdshaderinc"
#include "res://scripts/effets_zone/annonces/lisere.gdshaderinc"

uniform float large_m = 5.8;
uniform float long_m = 51.0;
uniform vec3 gravier : source_color = vec3(0.42, 0.33, 0.24);

void fragment() {
	vec2 p = vec2(UV.x * large_m, UV.y);
	float pixel = max(length(dFdx(p)), length(dFdy(p)));
	float dedans = min(p.x, large_m - p.x);
	float pres = 1.0 - clamp(UV.y / long_m, 0.0, 1.0);  // la pierre arrive de là
	vec3 lumiere = vec3(0.0);
	float voile = 0.0;
	// L'ombre qui file devant elle, en traînées.
	float file = textureLod(bruit, vec2(p.x * 0.42, p.y * 0.05 - TIME * 0.75), max(log2(pixel * 200.0), 0.0)).b;
	float sombre = (0.25 + 0.45 * pres) * smoothstep(0.7, 0.35, file);
	voile = max(voile, sombre);
	// Des gravats qui sautent et roulent vers le bas.
	vec2 q = vec2(p.x, p.y - TIME * 6.5) * 2.4;
	vec2 h = fract(sin(vec2(dot(floor(q), vec2(127.1, 311.7)), dot(floor(q), vec2(269.5, 183.3)))) * 43758.5453);
	float r = length((fract(q) - 0.3 - 0.4 * h) * vec2(1.0, 0.8));
	float caillou = step(0.62, fract(h.x * 57.0)) * (1.0 - smoothstep(0.1, 0.16 + pixel * 2.0, r));
	lumiere = mix(lumiere, gravier * (0.5 + 0.7 * h.y), caillou);
	voile = max(voile, caillou * 0.95);
	poser_le_lisere(dedans, p.y, pixel, lumiere, voile);
	float bout = smoothstep(0.0, 4.0, long_m - UV.y);
	ALBEDO = lumiere * bout;
	ALPHA = clamp(voile, 0.0, 1.0) * bout;
}
