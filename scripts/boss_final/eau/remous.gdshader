// L'eau d'un remous, vue du dehors : elle tord ce qui est derrière elle. À esquiver, elle
// noircit et un liseré de braise court au bord. À parer, l'or coule dessus. Après le coup, il
// ne reste que le front du choc, qui grandit et se perd.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "remous.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear;

varying vec3 dessus;

void vertex() {
	dessus = VERTEX;
	float n = textureLod(bruit, VERTEX.xy * 0.37 + VERTEX.z * 0.21 + cours * 0.13, 1.0).r - 0.5;
	VERTEX += NORMAL * n * (geste == 2 ? 0.06 : 0.16) * (0.4 + 0.6 * part);
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Des filets qui tournent autour de l'axe, de plus en plus serrés.
	float tour = atan(dessus.z, dessus.x) / TAU;
	vec2 coule = vec2(tour * 4.0 + cours * 0.35 + dessus.y * 0.35, dessus.y * 0.55 - cours * 0.08);
	float gros = textureLod(bruit, coule * 0.5, 0.0).r;
	float fin = textureLod(bruit, coule * vec2(1.0, 2.6) + (gros - 0.5) * 0.25, 0.0).b;
	float pli = gros * 0.6 + fin * 0.4 - 0.5;
	float choc = 0.0;
	float force = part;
	if (age >= 0.0) {
		choc = exp(-age * 5.0) * (1.0 - smoothstep(0.0, 0.75, face));
		force = choc * 1.6;
	}
	vec2 pousse = (vec2(pli, fin - 0.5) * 0.055 + NORMAL.xy * 0.03) * force * smoothstep(0.0, 0.35, face + choc);
	vec3 vu = textureLod(ecran, clamp(SCREEN_UV + pousse, 0.001, 0.999), 0.0).rgb;

	float filet = smoothstep(0.10, 0.02, abs(pli)) * (0.4 + 0.6 * smoothstep(0.35, 0.7, fin));
	float bord = pow(1.0 - face, 3.0);
	vec3 teinte;
	float a = smoothstep(0.0, 0.12, face);
	if (age >= 0.0) {
		teinte = vu + (geste == 2 ? couleur * 1.3 : vec3(0.7, 0.92, 0.96)) * choc * (0.35 + 0.9 * filet) * smoothstep(0.0, 0.2, face);
		a *= clamp(choc * 3.0, 0.0, 1.0);
	} else if (geste == 2) {
		// L'or : des veines vives qui coulent, un bord brûlant, et une lueur entre les deux.
		float veine = filet * (0.35 + 0.65 * part);
		teinte = mix(vu, couleur * 0.45, 0.22 * part) + couleur * (veine * 0.9 + 0.12 * part)
			+ mix(couleur, vec3(1.0, 0.97, 0.88), 0.6) * smoothstep(0.55, 0.95, bord * (0.8 + 0.6 * fin)) * (0.5 + 0.5 * part);
		a = 1.0;
	} else {
		// Le creux : l'eau s'assombrit, l'écume dessine le courant.
		teinte = vu * mix(1.0, 0.38 + 0.5 * gros, part * smoothstep(0.1, 0.8, face))
			+ vec3(0.42, 0.62, 0.66) * filet * (0.12 + 0.35 * part);
		// Un liseré mince, déchiré par le courant.
		float mince = smoothstep(0.30, 0.20, face) * smoothstep(0.02, 0.10, face) * smoothstep(0.42, 0.6, fin * 0.6 + gros * 0.5);
		teinte += couleur * mince * (0.5 + 0.7 * part) * 1.6;
		a = max(a, mince);
	}
	ALBEDO = teinte;
	// De tout près, il s'efface : traversé au dash, il ne remplit pas l'écran.
	ALPHA = a * reste * (geste == 2 ? 1.0 : smoothstep(2.0, 7.0, length(VERTEX)));
}
