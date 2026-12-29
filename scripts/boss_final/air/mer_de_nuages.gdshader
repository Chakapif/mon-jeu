shader_type spatial;
render_mode unshaded, shadows_disabled;
// La mer de nuages, loin sous les îlots. Un simple plan, posé au sommet des nuages : le
// regard s'y enfonce en quelques pas et ramasse la vapeur qu'il croise. Les bancs sont
// ronds, leurs bords fondent, et ils se cachent les uns les autres sans aucune facette.
// Opaque : les montagnes la percent, et rien ne se voit au travers.

const int PAS = 12;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 clair : source_color = vec3(0.6, 0.64, 0.69);
uniform vec3 sombre : source_color = vec3(0.17, 0.21, 0.28);
uniform vec2 vers_soleil = vec2(-0.9, 0.4);
uniform float epais_m = 20.0;
uniform float taille_m = 280.0;

varying vec3 monde;

// Les bancs, lus dans de petites versions du bruit : ils restent ronds.
float bancs(vec2 p) {
	float a = textureLod(bruit, p + TIME * 0.0011, 2.0).r;
	float b = textureLod(bruit, p.yx * 2.6 - TIME * 0.0016, 1.0).r;
	return smoothstep(0.1, 0.8, a * 0.58 + b * 0.42) * 0.84;
}

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 vers = monde - CAMERA_POSITION_WORLD;
	float loin = length(vers);
	vers /= loin;
	// En rasant, des pas moins longs : sinon ils sauteraient par-dessus les bancs.
	vec2 pas = vers.xz / max(-vers.y, 0.24) * epais_m / float(PAS) / taille_m;
	float trame = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec2 soleil = vers_soleil * 10.0 / taille_m;
	float pres = 1.0 - clamp(loin / 220.0, 0.0, 1.0);
	vec3 nuit = sombre * 0.82;
	vec3 jour = clair * 1.12;
	vec3 somme = vec3(0.0);
	float reste = 1.0;
	float avant = -1.0;
	for (int i = 0; i < PAS; i++) {
		float k = float(i) + 0.35 + 0.3 * trame;
		float hauteur = 1.0 - k / float(PAS);
		vec2 p = monde.xz / taille_m + pas * k;
		float banc = bancs(p);
		float bouillon = (textureLod(bruit, p * 7.1 + TIME * 0.004, 1.0).r - 0.45) * 0.34;
		float fin = textureLod(bruit, p * 23.0 - TIME * 0.007, 1.0).r - 0.5;
		// La vapeur traversée depuis le pas d'avant, pas seulement ici : ni marche, ni grain.
		float ici = banc + bouillon - hauteur + fin * 0.2 * pres;
		float dense = smoothstep(0.0, 0.4, i == 0 ? ici : (ici + avant) * 0.5) * 0.7;
		avant = ici;
		if (dense > 0.005) {
			// Le versant tourné vers le soleil s'éclaire ; le fond des creux reste dans l'ombre.
			float clarte = 0.1 + hauteur * 0.62 + (banc - bancs(p + soleil)) * 2.4 + bouillon * 0.55 + fin * 0.3;
			somme += reste * dense * mix(nuit, jour, clamp(clarte, 0.0, 1.0));
			reste *= 1.0 - dense;
			if (reste < 0.04) {
				break;
			}
		}
	}
	ALBEDO = somme + reste * sombre * 0.86;
}
