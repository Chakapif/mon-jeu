shader_type spatial;
// Un croc de pierre : un cône droit, plié le long d'une courbe (pied, coude, pointe) et glissé
// le long d'elle quand il sort de terre. Des fentes y luisent, plus fort près du passage.
// UV.x : le tour ; UV.y : 0 au pied, 1 à la pointe.

uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec2 pied;
uniform vec2 coude;
uniform vec2 pointe;
uniform float avance_m = 0.0;            // vers celui qui regarde le portail de face
uniform float rayon = 0.5;
uniform float longueur = 8.0;            // du croc, en mètres
uniform vec2 passage = vec2(2.5, 3.5);   // demi-largeur, demi-hauteur
uniform float hasard = 0.0;
uniform float sortie : hint_range(0.0, 1.0) = 1.0;    // 0 : tout entier sous terre
uniform vec3 sombre : source_color = vec3(0.1);
uniform vec3 claire : source_color = vec3(0.4);
uniform vec3 bout : source_color = vec3(0.3);
uniform vec3 fente : source_color = vec3(0.7, 0.4, 1.0);
uniform vec3 coeur : source_color = vec3(0.9, 0.8, 1.0);

varying vec3 ici;
varying vec3 grain;      // la place dans la pierre : la matière suit le croc quand il bouge
varying vec3 dehors;

void vertex() {
	float t = UV.y - (1.0 - sortie) * 1.12;
	vec2 depart = normalize(coude - pied);
	vec2 p = pied + depart * t * longueur;       // sous terre, il est droit
	vec2 sens = depart;
	if (t > 0.0) {
		p = mix(mix(pied, coude, t), mix(coude, pointe, t), t);
		sens = normalize(mix(coude - pied, pointe - coude, t));
	}
	vec2 cote = vec2(sens.y, -sens.x);
	grain = vec3(VERTEX.x * rayon, UV.y * longueur, VERTEX.z * rayon) + hasard;
	dehors = NORMAL;
	// Des bourrelets, comme sur une corne.
	float gros = rayon * (1.0 + 0.10 * sin(UV.y * 40.0 + hasard));
	VERTEX = vec3(p + cote * VERTEX.x * gros, avance_m + VERTEX.z * gros * 1.15 + UV.y * rayon);
	NORMAL = normalize(vec3(cote * NORMAL.x + sens * NORMAL.y, NORMAL.z));
	TANGENT = normalize(vec3(sens, 0.0));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
	ici = VERTEX;
}

vec2 hasard2(vec2 c) {
	return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3))) + hasard) * 43758.5453);
}

// La fente entre deux blocs. Le tour du croc se referme sur lui-même.
float fendu(vec2 p) {
	const float TOUR = 4.0;
	p += (texture(bruit, p * 0.21).ba - 0.5) * 0.7;
	vec2 i = floor(p);
	vec2 f = p - i;
	float a = 9.0;
	float b = 9.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 k = vec2(float(x), float(y));
			float d = length(k + hasard2(vec2(mod(i.x + k.x, TOUR), i.y + k.y)) - f);
			b = d < a ? a : min(b, d);
			a = min(a, d);
		}
	}
	return 1.0 - smoothstep(0.015, 0.10, b - a);
}

void fragment() {
	vec3 n = abs(normalize(dehors));
	vec3 p = grain * 0.45;
	vec3 c = n.x > n.z ? texture(roche, p.zy).rgb : texture(roche, p.xy).rgb;
	vec3 r = n.x > n.z ? texture(relief, p.zy).rgb : texture(relief, p.xy).rgb;
	float clair = pow(dot(c, vec3(0.333)), 0.55);
	vec3 pierre = mix(sombre, claire, clair);
	pierre = mix(pierre, bout * (0.4 + clair), smoothstep(0.45, 0.95, UV.y) * 0.85);
	// Près du passage, les fentes brûlent ; loin, elles couvent.
	float y = clamp(ici.y / (passage.y * 1.98), 0.0, 1.0);
	float ecart = abs(ici.x) - passage.x * 0.96 * sqrt(1.0 - pow(y, 1.7));
	float lien = exp(-max(ecart, 0.0) / passage.x * 1.8) * sortie;
	float part = smoothstep(0.40, 0.60, texture(bruit, grain.xy * 0.13 + 0.3).b);
	float creux = fendu(vec2(UV.x * 4.0, UV.y * longueur * 0.62 / (rayon * 2.0))) * part;
	float souffle = 0.8 + 0.2 * sin(TIME * 1.7 + ici.y * 0.8 + hasard);
	ALBEDO = pierre * (1.0 - 0.6 * creux);
	NORMAL_MAP = r;
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
	EMISSION = mix(fente, coeur, pow(creux, 5.0) * lien) * creux * (0.35 + 1.5 * lien) * souffle * (1.0 - 0.7 * UV.y);
	EMISSION += fente * pierre * lien * 1.2;
}
