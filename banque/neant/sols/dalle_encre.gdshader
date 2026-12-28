shader_type spatial;
// 2. L'encre : une eau noire qui tourne lentement autour du milieu, comme autour d'un
// trou noir, et où le ciel se reflète.
#include "res://scripts/boss_final/decor/dalle_neant.gdshaderinc"

uniform sampler2D encre : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float carreau = 17.0;
uniform float vitesse = 0.05;       // radians par seconde à 8 m du milieu
uniform float enroule = 1.5;        // force de la spirale
uniform float periode = 24.0;
uniform vec3 noir : source_color = vec3(0.05, 0.055, 0.075);
uniform vec3 volute : source_color = vec3(0.40, 0.46, 0.62);

void vertex() {
	ici = VERTEX;
	normale_ici = NORMAL;
	oeil_ici = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

vec2 tourner(vec2 m, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(m.x * c - m.y * s, m.x * s + m.y * c);
}

// Le milieu tourne plus vite. Deux temps se relaient, sinon l'encre s'étirerait sans fin.
vec4 remous(vec2 m, float taille, float decale) {
	float r = max(length(m), 1.2);
	float tour = vitesse * pow(8.0 / r, 1.2) * periode;
	float spirale = -enroule * log(r / 25.0);
	float t = fract(TIME / periode + decale);
	float u = fract(t + 0.5);
	vec4 a = texture(encre, tourner(m, spirale + tour * (t - 0.5)) / taille + 0.13);
	vec4 b = texture(encre, tourner(m, spirale + tour * (u - 0.5)) / taille + 0.57);
	return mix(a, b, abs(t * 2.0 - 1.0));
}

void fragment() {
	vec3 n = normalize(normale_ici);
	if (n.y < 0.5) {
		ALBEDO = noir;
		ROUGHNESS = 0.25;
		EMISSION = abs(n.y) > 0.5 ? vec3(0.0) : lueur_de_la_tranche(0.35);
	} else {
		vec2 m = ici.xz;
		vec3 regard = normalize(ici - oeil_ici);
		vec2 plus_bas = regard.xz / max(-regard.y, 0.25);
		vec4 haut = remous(m, carreau, 0.0);
		vec4 bas = remous(m + plus_bas * 1.1, carreau * 0.75, 0.31);
		float r = length(m);
		float d = distance_au_vide(m);
		float coeur = exp(-r * 0.16);
		vec3 lumiere = mix(volute, element * 1.1 + 0.1, step(0.02, dot(element, vec3(1.0))) * 0.8);
		float clair = haut.r * haut.r * 0.9 + haut.g * 0.10 + bas.r * bas.r * 0.4 + bas.b * bas.b * 0.10;
		ALBEDO = noir + lumiere * clair * 0.16;
		EMISSION = lumiere * (clair * (0.10 + 0.34 * coeur) + coeur * 0.05) + lueur_du_bord(d, haut.b);
		// De petites vagues : le reflet du ciel ondule.
		vec3 vague = normalize(vec3((haut.b - 0.5) * 0.10, 1.0, (haut.a - 0.5) * 0.10));
		float rase = pow(1.0 - max(dot(-regard, vague), 0.0), 4.0);
		EMISSION += ciel_derriere(reflect(regard, vague)) * (0.22 + 0.9 * rase);
		ROUGHNESS = 0.22;
		SPECULAR = 0.5;
	}
}
