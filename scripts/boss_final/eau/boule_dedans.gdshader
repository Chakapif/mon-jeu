shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;
// La boule d'eau vue de dedans : le jour qui perce la surface, très haut, l'eau trouble au
// loin, et le noir en dessous.
#include "res://scripts/boss_final/eau/peau_eau.gdshaderinc"

void fragment() {
	vec3 n = normalize(sens);
	float t = TIME * 0.01;
	// Le jour tombe un peu de côté, comme les rais.
	float haut = dot(n, normalize(vec3(-0.22, 1.0, 0.0)));
	float trouble = houle(n, 0.42, vec2(t * 0.3, -t * 0.2), 0.0);
	float a = houle(n, 0.9, vec2(t), 2.0);
	float b = houle(n.yzx, 1.35, vec2(-t * 1.3, t), 2.0);
	// Deux mailles qui se croisent : la lumière se noue là où elles se touchent.
	float maille = min(1.0 - abs(a - 0.5) * 3.6, 1.0 - abs(b - 0.5) * 3.6);
	maille = pow(clamp(maille, 0.0, 1.0), 5.0);
	float surface = smoothstep(0.25, 1.0, haut + (trouble - 0.5) * 0.35);
	float puits = smoothstep(0.80, 1.0, haut + (a - 0.5) * 0.10);
	vec3 loin = profond * (0.45 + 1.5 * trouble * trouble + 0.9 * smoothstep(-0.5, 0.4, haut));
	ALBEDO = loin + clair * jour * (surface * surface * (0.42 + 0.5 * maille) + puits * 0.35);
	ALPHA = 0.92;
}
