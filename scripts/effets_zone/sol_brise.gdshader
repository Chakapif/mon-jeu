// Le sol qui part, en un seul dessin : chaque morceau bouge seul, autour de son
// centre (CUSTOM0.xyz) et selon son tirage (CUSTOM0.w). UV.x : distance au bord du
// morceau ; UV.y : 1 sur les côtés et le dessous. COLOR : la couleur du sol.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;
#include "annonces/limite.gdshaderinc"

const int OMBRE = 1;
const int VIDE = 2;
const int NEANT = 3;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform int allure = 0;
uniform vec3 couleur : source_color = vec3(1.0, 0.16, 0.12);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 fond : source_color = vec3(0.01, 0.0, 0.02);  // la couleur du vide
uniform vec2 origine;
uniform float portee = 10.0;
uniform float onde_s = 0.12;    // du départ du coup jusqu'au bout de la zone
uniform float duree_s = 1.6;
uniform float age = 0.0;

varying float parti;
varying float profond;
varying vec2 grain;

mat3 tourner(vec3 axe, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 t = axe * (1.0 - c);
	return mat3(vec3(t.x * axe.x + c, t.x * axe.y + s * axe.z, t.x * axe.z - s * axe.y),
			vec3(t.y * axe.x - s * axe.z, t.y * axe.y + c, t.y * axe.z + s * axe.x),
			vec3(t.z * axe.x + s * axe.y, t.z * axe.y - s * axe.x, t.z * axe.z + c));
}

void vertex() {
	vec3 centre = CUSTOM0.xyz;
	float a = CUSTOM0.w;
	float b = fract(a * 7.31);
	float c = fract(a * 17.77);
	vec2 vers = centre.xz - origine;
	float loin = length(vers);
	vec2 sens = loin > 0.01 ? vers / loin : vec2(0.0);
	float t = max(age - loin / portee * onde_s - a * 0.07, 0.0);
	vec3 axe = normalize(vec3(b - 0.5, 0.25 * (a - 0.5), c - 0.5) + vec3(0.001));
	float angle = t * mix(1.5, 5.0, b) * (c > 0.5 ? 1.0 : -1.0);
	vec3 ou = centre;
	float taille = 1.0;
	if (allure == VIDE) {
		// L'onde le jette en l'air, puis tout retombe vers le milieu du trou.
		ou.y += t * mix(2.5, 7.5, b) * (1.2 - 0.5 * loin / portee) - 9.5 * t * t;
		ou.xz += sens * mix(0.4, 2.2, c) * (1.0 - exp(-4.0 * t));
		ou.xz = mix(ou.xz, origine, 0.55 * smoothstep(0.3, duree_s, t));
		angle *= 1.4;
		taille = 1.0 - smoothstep(duree_s * 0.7, duree_s, t);
	} else if (allure == NEANT) {
		// Défait : il saute, se ronge en lumière (fragment), et le vide l'aspire.
		ou.y += t * mix(1.0, 4.5, b * b) - 7.5 * t * t;
		ou.xz += sens * t * 0.4;
		angle *= 0.8;
	} else {
		// Soulevé par le coup, puis il tombe dans le vide.
		ou.y += t * mix(1.8, 8.5, b * b) - 9.0 * t * t;
		ou.xz += sens * t * mix(0.2, 1.6, c);
		taille = 1.0 - smoothstep(duree_s * 0.75, duree_s, t);
	}
	mat3 tourne = tourner(axe, angle);
	VERTEX = ou + tourne * (VERTEX - centre) * taille * dans_la_limite((MODEL_MATRIX * vec4(centre, 1.0)).xyz);
	NORMAL = tourne * NORMAL;
	parti = t;
	profond = clamp(-VERTEX.y / 9.0, 0.0, 1.0);
	grain = UV2;
}

void fragment() {
	vec3 lueur = mix(couleur, magie, 0.6);
	float tranche = UV.y;
	vec4 fin = texture(bruit, grain * 0.55);
	float bord = 1.0 - smoothstep(0.0, 0.05, UV.x + (fin.r - 0.4) * 0.07);
	vec3 clarte = lueur * exp(-parti * 7.0) * (bord * 1.1 + tranche * 0.35 * fin.b);
	if (allure == NEANT) {
		// Le bruit le ronge depuis ses bords.
		float tient = texture(bruit, grain * 0.3).r * 0.45 + fin.b * 0.25 + clamp(UV.x * 1.4, 0.0, 0.35);
		float ronge = parti * 1.35;
		if (tient < ronge) {
			discard;
		}
		float brule = 1.0 - smoothstep(0.0, 0.11, tient - ronge);
		clarte = mix(magie, vec3(1.0), pow(brule, 4.0)) * brule * brule * 1.15 * step(0.001, parti) + clarte * 0.6;
	}
	ALBEDO = mix(COLOR.rgb * mix(1.0, 0.4, tranche) * (0.7 + 0.6 * mix(0.5, texture(bruit, grain * 1.4).r, clamp(parti * 6.0, 0.0, 1.0))), fond, profond);
	ROUGHNESS = 1.0;
	EMISSION = clarte * (1.0 - profond);
}
