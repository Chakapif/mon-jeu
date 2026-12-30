// Ce que les matières de la dalle du Néant ont en commun : le ciel vu au travers, la
// lueur du bord des trous et la tranche. Tout est dans le repère de la dalle : quand elle
// se retourne, sa matière la suit.

uniform sampler2D bords : filter_linear, repeat_disable;      // bords_dalle.gd
uniform float etendue = 52.0;
uniform float portee_bord = 1.6;
uniform vec3 couleur_bord : source_color = vec3(0.70, 0.42, 1.0);
uniform float force_bord = 1.0;
// La lumière du secteur d'un élément ; noir : aucun élément ici.
uniform vec3 element : source_color = vec3(0.0);
uniform vec3 couleur_vide : source_color = vec3(0.38, 0.22, 0.62);

uniform sampler2D etoiles : source_color, filter_linear, repeat_enable;
uniform sampler2D nebuleuse : filter_linear, repeat_enable;
uniform mat3 vers_ciel;

// À remplir dans vertex() : la place, la face et la caméra, dans le repère de la dalle.
varying vec3 ici;
varying vec3 normale_ici;
varying vec3 oeil_ici;

// Le ciel, exactement derrière ce point : la dalle semble percée.
vec3 ciel_derriere(vec3 regard) {
	vec3 d = vers_ciel * regard;
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 n = textureLod(nebuleuse, uv, 0.0).rgb;
	return textureLod(etoiles, uv, 0.0).rgb * 2.0 + (n.r + n.g + n.b) * 0.1 * couleur_vide;
}

// Le ciel au fond d'une fissure : seulement des points froids sur du noir. La Voie lactée,
// vue par un trou étroit, ferait des taches beiges.
vec3 etoiles_au_fond(vec3 regard) {
	vec3 e = ciel_derriere(regard);
	return vec3(0.80, 0.90, 1.0) * smoothstep(0.55, 1.5, dot(e, vec3(0.4, 0.4, 0.3))) + couleur_vide * 0.012;
}

float distance_au_vide(vec2 m) {
	return texture(bords, m / etendue + 0.5).r * portee_bord;
}

vec3 teinte_du_bord() {
	float pose = max(element.r, max(element.g, element.b));
	return mix(couleur_bord, element * 1.2 + 0.25, pose * 0.75);
}

// Le bord est ébréché : [param grain] (0 à 1) mord dans la pierre, qui luit là où elle
// casse, puis une lueur s'éteint sur un mètre.
vec3 lueur_du_bord(float d, float grain) {
	float casse = d + (0.5 - grain) * 0.34;
	return teinte_du_bord() * force_bord * (smoothstep(0.20, 0.05, casse) * (0.30 + 0.90 * grain) + exp(-d * 4.5) * 0.20);
}

// La tranche, dans le trou : la pierre éclairée d'en haut, perdue dans le noir en bas.
vec3 lueur_de_la_tranche(float grain) {
	return teinte_du_bord() * force_bord * (exp(ici.y * 4.0) * (0.10 + 1.1 * grain * grain) + 0.01);
}
