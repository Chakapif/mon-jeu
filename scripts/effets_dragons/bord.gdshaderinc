// La limite d'une attaque de dragon : pas un trait, une fente de plus. Elle suit les mêmes
// fissures que le sol, la braise n'y perce que par endroits, et de petites fentes en partent.
// Elle passe au bord exact ou jusqu'à « deborde_m » au-dehors, jamais en dedans : qui se croit
// à l'abri l'est. Se range après annonces/lisere.gdshaderinc.

uniform float deborde_m = 0.3;

// Mètres jusqu'à la limite dessinée ; négatif dehors. « maille » : le réseau des fissures, dont
// chaque plaque (a) avance ou recule d'un bloc. « grain » : du bruit serré.
float bord_brise(float dedans, vec4 maille, float grain) {
	return dedans + deborde_m * clamp(0.85 * maille.a + 0.7 * (grain - 0.55), 0.0, 1.0);
}

// Ce qui reste du sol abîmé près de la limite : il se perd dans l'herbe, par plaques, sur un
// mètre de chaque côté. « tache » : du bruit large, autour de 0.
float gagne_l_herbe(float bord, float tache) {
	return smoothstep(-0.75, 0.75, bord - 0.1 + tache * 1.5) * smoothstep(-1.0, -0.6, bord);
}

// « fissure » : mètres jusqu'à la fissure la plus proche.
void poser_le_bord(float bord, float le_long, float fissure, vec2 place, float pixel, inout vec3 lueur, inout float voile) {
	if (geste == AUCUN) {
		return;
	}
	// Elle brûle par endroits, puis presque partout quand le coup va tomber.
	float souffle = textureLod(bruit, place * 0.21 + 0.7, 1.0).r;
	float perce = mix(0.16, 1.0, smoothstep(0.42, 0.62, souffle + 0.22 * smoothstep(0.7, 1.0, part)));
	perce = geste == PARER ? 1.0 : perce;
	if (bord > -0.02) {
		vec3 avec = lueur;
		float opaque = voile;
		poser_le_lisere(bord, le_long, pixel, avec, opaque);
		lueur = mix(lueur, avec, perce);
		voile = mix(voile, opaque, perce);
	}
	float la = smoothstep(0.0, 0.05, part) * tient();
	float rameau = (1.0 - smoothstep(0.02, 0.07 + pixel * 1.5, fissure)) * exp(-abs(bord) * 2.6) * la * perce;
	lueur = max(lueur, mix(lisere, lisere_vif, rameau) * rameau * 0.9);
	voile = max(voile, 0.85 * rameau);
}
