shader_type spatial;
// Le voile de la barrière de foudre (foudre_realiste.gd) : l'air chargé qui ferme le passage, même
// entre deux éclairs. UV : 0 à 1 sur toute la surface qui arrête, le bas à 0.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D filets : filter_linear_mipmap, repeat_enable;
uniform vec2 taille = vec2(6.0, 14.0);
uniform vec3 teinte = vec3(0.30, 0.46, 0.85);
uniform float force = 0.5;
void fragment() {
	vec2 p = UV * taille;
	float a = texture(filets, p * vec2(0.16, 0.11) + vec2(TIME * 0.05, -TIME * 0.31)).b;
	float b = texture(filets, p * vec2(0.23, 0.19) + vec2(-TIME * 0.09, TIME * 0.17)).b;
	float veine = 1.0 - abs(a - b) * 5.5;              // là où les deux nuages se croisent : un filament
	float bas = exp(-p.y * 0.55);
	float corps = 0.16 + 0.5 * bas + pow(max(veine, 0.0), 5.0) * (0.55 + bas);
	float bord = smoothstep(0.0, 0.04, min(UV.x, 1.0 - UV.x));
	float tremble = 0.82 + 0.18 * sin(TIME * 31.0) * sin(TIME * 7.3);
	ALBEDO = teinte * corps * force * tremble * mix(0.6, 1.0, bord) * smoothstep(1.0, 0.65, UV.y);
	ALPHA = 1.0;
}
