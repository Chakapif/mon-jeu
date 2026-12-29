// L'eau d'un remous, dans toute son épaisseur. À esquiver : de l'encre qui s'enroule au
// milieu, et des filaments de braise qui courent sur la peau de la boule. À parer : une eau
// claire dans un filet de lumière, comme le soleil au fond de l'eau. Le bord est déchiré : des
// langues d'eau s'y enroulent et touchent la limite, d'autres s'arrêtent avant. Le milieu reste
// dégagé : le héros y est. Après le coup, il ne reste que le front du choc, qui se perd.
// L'image de l'écran n'est pas relue : ce qui est transparent derrière y manque, et ferait noir.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "remous.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D profond : hint_depth_texture, repeat_disable, filter_nearest;

uniform int pas_encre = 6;  // par pixel ; 0 : pas d'encre (« remous » dans eau.json)
const float PEAU = 0.965;  // où courent les fils, en part du rayon : juste sous le bord

varying vec3 dessus;
varying vec3 oeil;

void vertex() {
	dessus = VERTEX;
	oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// L'encre en ce point : l'eau tourne d'autant plus vite qu'on est près du milieu.
float encre(vec3 p, out float fin, out vec3 q) {
	float r = length(p);
	q = tourner(p, -cours * 0.7 - (1.0 - r) * (0.7 + 1.3 * part));
	q += (textureLod(bruit, q.yz * 0.5 + vec2(0.3, 0.0), 1.0).r - 0.5) * 0.7;  // sans quoi elle file en bandes
	fin = textureLod(bruit, q.xy * 0.62 + q.z * vec2(0.41, 0.17) - vec2(0.0, cours * 0.05), 0.0).b;
	return textureLod(bruit, q.xz * 0.42 + q.y * vec2(0.23, -0.40) + 0.1, 1.0).r * 0.75 + fin * 0.35 - 0.12 * r;
}

// La même, un peu plus haut, pour l'ombre : les grosses volutes suffisent, et ce qui tord
// l'eau n'a presque pas changé.
float encre_au_dessus(vec3 q, float r, float fin) {
	q.y += 0.16;
	return textureLod(bruit, q.xz * 0.42 + q.y * vec2(0.23, -0.40) + 0.1, 1.0).r * 0.75 + fin * 0.35 - 0.12 * r;
}

// Une nappe de bruit posée sur la boule par ses trois côtés.
vec4 nappe(vec3 e, vec3 poids, float serre, float glisse, float tord, float flou) {
	return textureLod(bruit, e.yz * serre + vec2(glisse + tord, -tord), flou) * poids.x
			+ textureLod(bruit, e.xz * serre + vec2(tord, glisse - tord), flou) * poids.y
			+ textureLod(bruit, e.xy * serre + vec2(glisse - tord, tord), flou) * poids.z;
}

// L'eau s'enroule : le haut est en avance sur le bas, de plus en plus. La torsion est bornée,
// et le tour se fait d'un bloc : les fils ne s'étirent jamais.
vec3 enrouler(vec3 p) {
	return tourner(p, -cours * 0.45 - p.y * (0.7 + 1.1 * part));
}

// Où le bord tient encore, au point [param p] de la peau. [param droit] : 0 à la limite, 1 au milieu.
float dechirer(vec3 p, float droit) {
	vec3 e = enrouler(p);
	float n = textureLod(bruit, e.xz * 0.38 + e.y * vec2(0.31, -0.22), 1.0).r * 0.7
			+ textureLod(bruit, e.xy * 0.9 + e.z * 0.37 - cours * 0.03, 1.0).b * 0.3;
	float manque = 0.5 * smoothstep(0.32, 0.62, n);
	return smoothstep(manque, manque + 0.2, droit);
}

// La lumière des fils en ce point de la peau. [param rase] : de 1, vu de côté, à 0, de face.
vec3 fils(vec3 p, float rase, float flou) {
	vec3 e = enrouler(p);
	vec3 poids = pow(abs(e), vec3(5.0));
	poids /= poids.x + poids.y + poids.z;
	float tord = (textureLod(bruit, e.xy * 0.6 + vec2(e.z * 0.3, -cours * 0.04), 1.0).r - 0.5) * 0.35;
	float a = nappe(e, poids, 0.55, cours * 0.02, tord, flou).b;
	float b = nappe(e, poids, 0.9, 0.4 - cours * 0.03, tord, flou).b;
	float large = nappe(e, poids, 0.3, 0.2, tord, 1.0).r;
	float epais = mix(1.0, 2.8, rase);  // de côté, on en traverse plus
	if (geste == 2) {
		float voile = pow(clamp(min(a, b + 0.12) * 1.3, 0.0, 1.0), 11.0 - 3.0 * part) * (0.5 + 1.5 * part) + (0.03 + 0.05 * part) * large;
		float fil = pow(clamp(a * 1.2, 0.0, 1.0), 18.0) * (0.5 + 2.2 * part);
		return couleur * (vec3(1.0, 0.74, 0.40) * voile * epais + fil);
	}
	// La braise couve par endroits, jamais tout autour.
	float ou = smoothstep(0.40, 0.62, large + 0.10 * part);
	float voile = pow(clamp(min(a, b + 0.15) * 1.3, 0.0, 1.0), 6.0) * (0.25 + 0.6 * part) * ou + 0.03 * large;
	float fil = pow(clamp(a * 1.2, 0.0, 1.0), 12.0) * (0.6 + 2.6 * part) * ou;
	return couleur * vec3(1.3, 1.04, 0.78) * voile * epais + vec3(1.0, 0.24, 0.045) * fil;
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	if (age >= 0.0) {
		// Le front du choc : une gerbe déchirée qui s'ouvre, un éclat blanc sur sa tranche.
		float n = textureLod(bruit, dessus.xy * 0.4 + dessus.z * 0.3, 0.0).b - 0.5;
		float choc = exp(-age * 5.0) * (1.0 - smoothstep(0.0, 0.7, face + n * 0.3))
				* dechirer(dessus, face);
		vec3 eclat = geste == 2 ? couleur : vec3(0.55, 0.78, 0.82);
		ALBEDO = eclat * choc * (0.35 + 0.8 * max(n, 0.0));
		ALPHA = clamp(choc * 0.25, 0.0, 1.0);
	} else {
		vec3 va = normalize(dessus - oeil);
		float milieu = -dot(oeil, va);
		float ecart = milieu * milieu - dot(oeil, oeil);
		float demi = sqrt(max(1.0 + ecart, 0.0));
		float entre = max(milieu - demi, 0.0);
		// Une tentacule ou un nageur s'y enfonce : on s'arrête sur lui.
		vec4 fond = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, textureLod(profond, SCREEN_UV, 0.0).r) * 2.0 - 1.0, 1.0);
		float bute = length(fond.xyz / fond.w) / max(length(VERTEX), 0.001) * length(dessus - oeil);
		float passe = 1.0;
		vec3 recu = vec3(0.0);
		if (geste == 2) {
			passe = exp(-2.0 * demi * (0.15 + 0.25 * part));
		} else {
			float pas = max(min(milieu + demi, bute) - entre, 0.0) / float(max(pas_encre, 1));
			float grain = fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584))));
			float seuil = mix(0.60, 0.43, part);
			for (int i = 0; i < pas_encre; i++) {
				vec3 p = oeil + va * (entre + pas * (float(i) + grain));
				float fin;
				vec3 q;
				float n = encre(p, fin, q);
				// Le bord s'effiloche, mais ne sort jamais de la boule.
				float dense = smoothstep(seuil, seuil + 0.20, n) * (1.0 - smoothstep(0.68, 0.97, length(p) + (0.62 - n) * 0.6));
				if (dense < 0.002) {
					continue;
				}
				// La lumière vient d'en haut : le dessous de chaque volute est noir.
				float ombre = clamp(n - encre_au_dessus(q, length(p + vec3(0.05, 0.16, 0.0)), fin) + 0.10, 0.0, 0.35);
				vec3 eau = mix(vec3(0.003, 0.009, 0.014), vec3(0.10, 0.21, 0.24), pow(ombre * 2.6, 1.4));
				float prend = 1.0 - exp(-dense * pas * mix(3.0, 9.0, part));
				recu += eau * (geste == 0 ? 1.8 : 1.0) * prend * passe;
				passe *= 1.0 - prend;
				if (passe < 0.02) {
					break;  // plus rien ne se voit derrière
				}
			}
		}
		// Les fils passent devant et derrière lui : c'est ce qui donne son volume à la boule.
		float peau = ecart + PEAU * PEAU;
		if (geste != 0 && peau > 0.0) {
			peau = sqrt(peau);
			float droit = peau / PEAU;  // 1 au milieu du disque, 0 à son bord
			float flou = max(log2(0.8 * length(VERTEX) / max(rayon, 0.1)), 0.0);
			float garde = 1.0 - 0.72 * smoothstep(0.45, 0.95, droit);
			float rase = clamp((1.0 / max(droit, 0.35) - 1.0) / 1.86, 0.0, 1.0);
			if (milieu - peau > 0.0 && milieu - peau < bute) {
				vec3 devant = oeil + va * (milieu - peau);
				recu += fils(devant, rase, flou) * garde * dechirer(devant, droit);
			}
			if (milieu + peau < bute) {
				vec3 derriere = oeil + va * (milieu + peau);
				recu += fils(derriere, rase, flou) * garde * 0.45 * passe * dechirer(derriere, droit);
			}
		}
		// De tout près, il s'efface : traversé au dash, il ne remplit pas l'écran.
		float voit = reste * smoothstep(0.0, 0.10, face) * (geste == 2 ? 1.0 : smoothstep(2.0, 7.0, length(VERTEX)));
		ALBEDO = recu * voit;
		ALPHA = (1.0 - passe) * voit;
	}
}
