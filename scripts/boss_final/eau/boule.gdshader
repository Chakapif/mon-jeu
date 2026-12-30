shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
// La boule d'eau vue de dehors : une eau sombre, sa houle, et le ciel qui accroche le bord.
#include "res://scripts/boss_final/eau/peau_eau.gdshaderinc"

void fragment() {
	vec3 n = normalize(sens);
	float t = TIME * 0.012;
	float a = houle(n, 0.8, vec2(t), 0.0);
	float b = houle(n, 2.3, vec2(-t * 1.7), 0.0);
	// Les rides penchent la peau : le reflet du ciel se brise au lieu de cercler la boule.
	float bord = pow(clamp(1.0 - abs(dot(normalize(NORMAL), normalize(-vue))) + (b - 0.5) * 0.22, 0.0, 1.0), 3.0);
	float ride = smoothstep(0.52, 0.8, a * 0.6 + b * 0.4);
	float dessus = smoothstep(-0.2, 1.0, n.y);
	ALBEDO = mix(profond * (0.6 + 0.8 * b) + clair * 0.10 * dessus * jour, ciel, clamp(bord * (0.35 + 0.75 * a) + ride * 0.07 * (0.3 + dessus), 0.0, 1.0));
	ALPHA = clamp(0.5 + bord * 0.45 + ride * 0.12, 0.0, 0.96);
}
