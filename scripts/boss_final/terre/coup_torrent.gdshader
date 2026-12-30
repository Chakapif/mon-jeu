// Le torrent d'acide : une masse qui roule, épaisse au milieu. Son front est un bourrelet rond,
// plus haut, au bord inégal, crêté d'écume. En se vidant il s'affaisse en flaque et se troue. Le maillage est une grille : VERTEX.x en travers (de -1 à 1), VERTEX.y le long
// (de 0 à 1).
shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert;
#include "coup_matieres.gdshaderinc"

uniform float demi = 4.5;
uniform float front = 19.0;   // jusqu'où il est arrivé
uniform float haut_m = 3.0;
uniform float reste = 1.0;    // de 1 à 0 : il se vide

varying vec2 ici_m;
varying float cote;
varying float devant;  // mètres jusqu'au front, à cet endroit
varying float monte;

// Jusqu'où il est arrivé, à cet endroit de sa largeur : jamais plus loin que « front ».
float bout(float x) {
	float u = x / demi;
	float n = textureLod(bruit, vec2(x * 0.085 + 0.2, TIME * 0.3), 0.0).r;
	return front - min(0.8 * u * u + 1.6 * smoothstep(0.25, 0.75, n), front * 0.5);
}

float houle(vec2 p) {
	return 0.6 * textureLod(bruit, vec2(p.x * 0.055, p.y * 0.026 - TIME * 0.75), 0.0).r
			+ 0.4 * textureLod(bruit, vec2(p.x * 0.17 + 0.3, p.y * 0.075 - TIME * 1.7), 0.0).r;
}

float dos(vec2 p) {
	float u = clamp(p.x / demi, -1.0, 1.0);
	float arche = sqrt(max(1.0 - u * u, 0.0));
	float loin = bout(p.x) - p.y;
	float t = clamp(loin / 2.6, 0.0, 1.0);
	float nez = sqrt(t * (2.0 - t));  // un quart de rond, pas une falaise
	float bosses = textureLod(bruit, p * 0.16 + vec2(0.0, -TIME * 0.6), 0.0).r - 0.45;
	float crete = 1.0 + (0.45 + 0.9 * bosses) * exp(-pow((loin - 2.4) / 1.7, 2.0));
	return haut_m * arche * mix(0.35, 1.15, houle(p)) * crete * nez * reste * reste;
}

void vertex() {
	// Les rangs se serrent vers le front : c'est là que la forme tourne.
	vec2 p = vec2(VERTEX.x * demi, (1.0 - pow(1.0 - VERTEX.y, 1.8)) * front);
	ici_m = p;
	cote = VERTEX.x;
	devant = bout(p.x) - p.y;
	float h = dos(p);
	monte = h;
	float dx = dos(p + vec2(0.3, 0.0)) - h;
	float dz = dos(p + vec2(0.0, 0.3)) - h;
	NORMAL = normalize(vec3(-dx, 0.3, -dz));
	VERTEX = vec3(p.x, h + 0.03, p.y);
}

void fragment() {
	// Au front, la matière se lit le long de la peau et sans être étirée : des paquets, pas des rayures.
	float tete = smoothstep(5.0, 1.5, devant);
	vec2 peau = vec2(ici_m.x, ici_m.y - monte);
	float filets = mix(texture(bruit, vec2(ici_m.x * 0.16, ici_m.y * 0.03 - TIME * 1.1)).r,
			texture(bruit, peau * 0.12 + vec2(0.0, -TIME * 0.45)).r, tete);
	float fins = mix(texture(bruit, vec2(ici_m.x * 0.6, ici_m.y * 0.11 - TIME * 2.6)).b,
			texture(bruit, peau * 0.37 + vec2(0.3, -TIME * 0.8)).b, tete);
	float bord = abs(cote) + (filets - 0.5) * 0.3;
	// Il se vide : des trous ronds s'ouvrent dans la flaque et la mangent.
	float trous = texture(bruit, ici_m * 0.10 + 0.4).r * 0.75 + texture(bruit, ici_m * 0.31).r * 0.25;
	float vide = smoothstep(0.55, 0.0, reste);
	if (bord > 0.97 || devant < 0.25 * fins || trous < vide * 0.95 || trop_pres(FRAGCOORD.xy, length(VERTEX))) {
		discard;
	}
	float ecume = clamp(smoothstep(0.52, 0.72, filets) * 0.7 + smoothstep(0.55, 0.8, fins) * 0.5
			+ smoothstep(0.75, 0.97, bord) * 0.8 + smoothstep(0.9, 0.1, devant) * 0.6, 0.0, 1.0);
	ecume *= (0.55 + 0.75 * fins) * mix(1.0, 0.75, tete) * mix(0.5, 1.0, reste);
	float mince = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = acide_mat(ecume);
	EMISSION = acide_luit(ecume, clamp(mince + 0.35 * filets, 0.0, 1.0));
	ROUGHNESS = mix(0.1, 0.7, ecume);
	SPECULAR = 0.6;
}
