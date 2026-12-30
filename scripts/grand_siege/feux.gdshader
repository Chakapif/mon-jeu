shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Les feux froids de l'armée : une torche pour dix soldats. Une image plate face à la caméra,
// avec un cœur, une flamme et un halo. De loin, c'est elle qu'on lit, pas les corps.

#include "armee.gdshaderinc"

uniform vec3 coeur : source_color = vec3(0.82, 0.95, 1.0);
uniform vec3 flamme : source_color = vec3(0.16, 0.5, 0.78);
uniform float force = 1.5;
uniform float hauteur_du_feu = 2.55;

varying float hasard;
varying float brule;

void vertex() {
	vec2 vers;
	vec3 sol = place(INSTANCE_CUSTOM, vers);
	hasard = INSTANCE_CUSTOM.w;
	float tombe = a_terre(sol.xz, hasard);
	brule = tombe <= 0.0 ? 1.0 : exp(-3.5 * tombe);
	vec3 ici = sol + renverse(vec3(0.0, hauteur_du_feu + coup * 0.42, 0.0), tombe, sol.xz, hasard);
	vec4 vue = VIEW_MATRIX * vec4(ici, 1.0);
	float loin = -vue.z;
	// Au loin, il ne descend jamais sous deux ou trois points de l'écran : sinon il clignote.
	// De près, une petite flamme : à taille pleine, elle cacherait celui qui la porte.
	float taille = max(mix(0.8, 1.9, smoothstep(12.0, 60.0, loin)), loin * 0.024);
	vue.xy += VERTEX.xy * taille;
	vue.z += 0.4;
	POSITION = PROJECTION_MATRIX * vue;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float t = horloge * 7.0 + hasard * 80.0;
	float vacille = 0.82 + 0.18 * sin(t) * sin(t * 0.37 + 2.0);
	vec2 f = p * vec2(3.6, 2.1) + vec2(sin(t * 0.8 + p.y * 4.0) * 0.18 * max(-p.y, 0.0), 0.25);
	f.x *= 1.0 + max(-f.y, 0.0) * 1.3;
	float langue = 1.0 - smoothstep(0.0, 0.62, length(f));
	float halo = pow(clamp(1.0 - length(p), 0.0, 1.0), 2.6);
	ALBEDO = (coeur * langue * langue * 1.6 + flamme * (langue * 0.9 + halo * 0.34)) * vacille * force * brule;
}
