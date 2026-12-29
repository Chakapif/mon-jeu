// Le corps du Sorcier : un métal noir et usé, qui se fend sur l'espace.
// UV2 : la place du point sur le corps au repos (de côté ; hauteur en mètres). Les fentes
// tiennent donc au corps quand il bouge.

uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D orm : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 facteur : source_color = vec4(1.0);  // la couleur d'origine du morceau
uniform vec3 teinte : source_color = vec3(0.5, 0.52, 0.58);
uniform float gris = 0.8;      // part de la couleur d'origine qu'on retire
uniform float clair = 1.0;
uniform float metal = 0.5;
uniform float brillant = 0.5;  // le tissu ne renvoie presque rien
uniform float remplir = 0.2;   // un peu de lumière partout : il reste lisible sur le noir

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;  // rouge : les fentes ; vert : des nuages
uniform float fissures = 0.0;  // 0 : entier ; 1 : dévoré par le vide
uniform float fentes_max = 1.0;
uniform float vide = 0.0;      // 1 : tout ce morceau est un trou dans l'espace
uniform float bas = -1.0;
uniform float bas_haut = 0.5;

uniform vec3 vif : source_color = vec3(0.7, 0.42, 1.0);      // le bord des fentes, sa silhouette
uniform vec3 autour : source_color = vec3(0.38, 0.22, 0.62);  // le fond du vide, le bas rongé
uniform vec3 reflet_teinte : source_color = vec3(0.5, 0.53, 0.68);  // un contre-jour froid, pas un trait de lumière
uniform float reflet_froid = 0.0;  // 1 : ses bords prennent « reflet_teinte », 0 : « vif »
uniform float reflet = 0.6;
uniform float reflet_part = 1.0;
uniform float fuite = 1.0;     // la lumière qui déborde des fentes sur le métal
uniform float fuite_large = 0.06;
uniform float dedans = 1.0;    // la lumière sous l'armure : on la voit entre les plaques
uniform float lueur = 0.0;     // une lumière partout : la lame, qu'on doit voir de loin
uniform float etoffe = 0.0;    // 1 : un tissu. COLOR.r : 0 au creux d'un pli, 1 sur son arête ; COLOR.g : 0 au bord déchiré
uniform vec3 usure : source_color = vec3(0.1);  // ses arêtes et ses bords, râpés
uniform float lustre = 0.0;    // le reflet qui court sur ses plis

uniform sampler2D etoiles : source_color, filter_linear, repeat_enable;
uniform sampler2D nebuleuse : filter_linear, repeat_enable;
uniform mat3 vers_ciel;
uniform float retrait = 0.0;   // mètres : il rentre sous son armure en morceaux

#include "avale.gdshaderinc"

const float MAILLE = 0.5;      // répétitions du dessin des fentes par mètre
const float TRAIT = 0.03;
const vec3 D_OU = vec3(-0.42, 0.55, 0.72);  // d'où vient le lustre d'un tissu, vu de la caméra

varying vec3 monde;
varying float parti;           // 1 : ce morceau s'est envolé loin du corps

#ifdef PLAQUES
#include "plaques.gdshaderinc"
#endif

void vertex() {
	parti = 0.0;
#ifdef PLAQUES
	envoler(VERTEX, NORMAL, TANGENT, CUSTOM0, CUSTOM1, parti);
#else
	VERTEX = etirer(VERTEX - NORMAL * retrait);
#endif
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Le ciel, exactement derrière ce point.
vec3 ciel_derriere(vec3 regard) {
	vec3 d = vers_ciel * regard;
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 n = textureLod(nebuleuse, uv, 0.0).rgb;
	return textureLod(etoiles, uv, 0.0).rgb * 2.0 + ((n.r + n.g + n.b) * 0.2 + 0.06) * autour;
}

void fragment() {
	vec2 p = UV2;
	float gros = texture(bruit, p * 0.55 + vec2(0.13, -TIME * 0.004)).g;
	float fin = texture(bruit, p * 1.3 + vec2(0.37, TIME * 0.012)).g;

	// Le bas, rongé.
	float reste = 10.0;
	if (bas > -0.5) {
		reste = (p.y - bas) / bas_haut - (gros * 0.65 + fin * 0.35 - 0.5) * 1.9;
		if (reste < 0.0) {
			discard;
		}
	}
	float ronge = 1.0 - smoothstep(0.0, 0.16, reste);

	// Les fentes : plus nombreuses et plus larges à chaque duel. À la fin, elles se rejoignent.
	// Un morceau qui s'envole redevient du métal : on y reconnaît son armure.
	float part = fissures * fentes_max * mix(1.0, 0.35, parti);
	float cellule = texture(bruit, p * MAILLE + (fin - 0.5) * 0.03).r;
	float ou = smoothstep(0.88 - part * 0.62, 1.16 - part * 0.62, gros + 0.45 * step(0.001, part) * (1.0 - smoothstep(0.0, 1.3, reste)));
	float l = mix(0.09, 0.26, part) * ou * step(0.001, part);
	float dans = (1.0 - smoothstep(l * 0.75, l + 0.012, cellule)) * step(0.004, l);
	float bord = (1.0 - smoothstep(0.0, TRAIT, abs(cellule - l))) * smoothstep(0.01, 0.05, l);
	float pris = (part - 0.62) * 1.25 - (0.75 - gros * 0.62 - fin * 0.38);
	dans = max(dans, smoothstep(-0.012, 0.012, pris));
	bord = max(bord * (1.0 - smoothstep(0.0, 0.03, pris)), 1.0 - smoothstep(0.0, 0.035, abs(pris)));
	// Ce qui s'échappe des fentes : fort au bord, puis plus rien, et jamais partout pareil.
	float souffle = smoothstep(0.3, 0.72, texture(bruit, p * 0.8 + vec2(TIME * 0.01, -TIME * 0.05)).g);
	float echappe = exp(-max(cellule - l, 0.0) / fuite_large) * smoothstep(0.004, 0.05, l) * (0.25 + 1.2 * souffle);
	dans = max(max(dans, vide), smoothstep(0.35, 0.9, ronge));

	vec3 c = texture(couleur, UV).rgb * facteur.rgb;
	c = mix(c, vec3(dot(c, vec3(0.3, 0.5, 0.2))), gris) * teinte * clair;
	vec3 luit = vec3(0.0);
	if (etoffe > 0.0) {
		// Râpé sur les arêtes et aux bords, par plaques ; sombre au creux des plis.
		float grain = texture(bruit, UV * vec2(5.0, 9.0)).g;
		float rape = max(smoothstep(0.55, 1.0, COLOR.r) * 0.8, 1.0 - smoothstep(0.0, 0.7, COLOR.g));
		c = mix(c, usure, etoffe * rape * smoothstep(0.3, 0.7, grain));
		c *= mix(1.0, 0.25 + 0.75 * COLOR.r, etoffe);
		float vers = max(dot(normalize(NORMAL), normalize(D_OU)), 0.0);
		luit = reflet_teinte * etoffe * lustre * pow(vers, 5.0) * COLOR.r * (0.5 + grain);
	}
	vec3 m = texture(orm, UV).rgb;
	float rasant = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.5);

	ALBEDO = c * (1.0 - dans);
	METALLIC = m.b * metal * (1.0 - dans);
	ROUGHNESS = clamp(m.g * 0.95, 0.12, 1.0);
	SPECULAR = brillant * (1.0 - dans);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0 - dans;
	EMISSION = (c * remplir + luit) * (1.0 - dans)
			+ dans * ciel_derriere(normalize(monde - CAMERA_POSITION_WORLD))
			+ vif * bord * (1.0 - vide)
			+ autour * ronge
			+ vif * lueur
			+ mix(vif, autour, 0.35) * fuite * echappe * (1.0 - dans)
			+ mix(vif * mix(0.35, 1.3, dans), mix(reflet_teinte * (0.35 + 0.65 * gros), vif, dans), reflet_froid) * reflet * reflet_part * rasant;
#ifndef PLAQUES
	// Le revers des plaques : la lumière qu'il a sous son armure sort par les interstices.
	if (reflet_froid > 0.5 && !FRONT_FACING && bas < 0.0 && vide < 0.5) {
		ALBEDO *= 0.2;
		EMISSION = mix(autour, vif, souffle) * dedans * (0.35 + 0.65 * souffle);
	}
#endif
#ifdef PLAQUES
	if (!FRONT_FACING) {       // le dedans de l'armure : là où était le vide
		ALBEDO *= 0.25;
		EMISSION = autour * 0.35 + vif * bord * 0.6;
	}
#endif
}
