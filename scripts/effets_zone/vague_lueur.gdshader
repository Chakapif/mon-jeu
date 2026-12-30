// La lumière au creux de la vague de roche, debout derrière les dalles ; et devant elle, le
// sol qui se fend et s'assombrit. UV.x : l'angle, de 0 à 1 ; UV.y : de bas en haut, ou du
// milieu vers la vague. UV2.x : 1 au sol.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "vague.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 magie : source_color = vec3(0.7, 0.42, 1.0);
uniform vec2 centre;
uniform float rayon = 5.0;
uniform float epaisseur = 0.4;
uniform float force = 1.0;
uniform float age = -1.0;
uniform float reste_s = 0.8;

const float DEVANT_M = 3.8;  // jusqu'où le sol se fend avant elle

varying vec2 place;  // dans le repère du sol : les fentes ne bougent pas avec le héros

void vertex() {
	vec2 sens = vec2(cos(UV.x * TAU), sin(UV.x * TAU));
	float r = max(mix(rayon + 0.12, rayon + epaisseur - (1.0 - UV.y) * (DEVANT_M + epaisseur), UV2.x), 0.0);
	place = sens * r + centre;
	VERTEX = vec3(sens.x * r, mix(UV.y * sommet_a(rayon) * 0.6, 0.06, UV2.x), sens.y * r);
}

void fragment() {
	float reste = (1.0 - smoothstep(0.0, 0.8, max(age, 0.0) / reste_s)) * force;
	if (UV2.x > 0.5) {
		float pres = pow(UV.y, 1.4);
		// De longues fentes qui serpentent, et quelques-unes plus fines entre elles.
		vec2 tord = (texture(bruit, place * 0.23).gb - 0.5) * 0.12;
		float fil = abs(texture(bruit, place * 0.075 + tord).r - 0.5);
		float fin = abs(texture(bruit, place * 0.16 - tord + 0.4).r - 0.5);
		float fente = exp(-fil * 55.0) + 0.5 * exp(-fin * 70.0) * smoothstep(0.4, 0.8, pres);
		float halo = exp(-fil * 14.0);
		float bat = 0.8 + 0.2 * sin(TIME * 16.0 - UV.y * 9.0);
		ALBEDO = magie * (fente * 1.6 + halo * 0.4) * pres * bat * reste;
		ALPHA = 0.85 * pres * reste;
	} else {
		float langue = texture(bruit, vec2(UV.x * 14.0, UV.y * 0.25 - TIME * 0.7)).b;
		// Au pied seulement : plus haut, elle passerait devant la roche et la rendrait claire.
		ALBEDO = magie * pow(1.0 - UV.y, 3.0) * (0.3 + 0.9 * langue) * reste;
		ALPHA = 0.0;
	}
}
