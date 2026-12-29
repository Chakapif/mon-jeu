// La bande du mur de feu : le sol se bombe en mottes, se fend et couve, puis s'ouvre et
// brûle. Une tuile par tronçon ; ses quatre coins et ses heures viennent de l'instance :
// ni maillage à refaire ni attente quand la bande suit le joueur (mur.gd).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, skip_vertex_transform;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float part = 0.0;       // l'annonce, de 0 à 1
uniform float temps = -10.0;    // secondes depuis le premier feu ; négatif : pas encore
uniform float force = 1.0;      // le feu, avant qu'il s'éteigne
float tient() { return force; }
#include "res://scripts/effets_zone/annonces/lisere.gdshaderinc"
#include "bord.gdshaderinc"

uniform sampler2D herbe : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_herbe : source_color = vec3(1.0);
uniform vec3 teinte_terre : source_color = vec3(1.0);
uniform vec3 seche : source_color = vec3(0.42, 0.31, 0.13);
uniform vec3 suie : source_color = vec3(0.02, 0.017, 0.015);
uniform vec3 braise : source_color = vec3(0.82, 0.34, 0.11);
uniform vec3 vive : source_color = vec3(1.0, 0.7, 0.28);
uniform float leve_m = 0.75;

const float DEHORS = 1.0;  // la bande dépasse d'autant : ses bords se perdent dans l'herbe

varying vec3 monde;
varying vec3 dans;    // place en travers (m depuis le bord), le long, et heure
varying float haut;
varying float moitie;   // mètres jusqu'au bord exact ; négatif dehors

float mottes(vec2 p) {
	vec4 a = textureLod(bruit, p * 0.09, 0.0);
	vec4 b = textureLod(bruit, p * 0.26 + 0.4, 0.0);
	return clamp(smoothstep(0.3, 0.75, a.r) * 0.7 + smoothstep(0.35, 0.8, b.g) * 0.6, 0.0, 1.0);
}

void vertex() {
	// VERTEX.x : d'un bout à l'autre du tronçon ; VERTEX.z : d'un bord à l'autre.
	vec3 a = mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].xyz, VERTEX.x);
	vec3 b = mix(MODEL_MATRIX[1].xyz, MODEL_MATRIX[3].xyz, VERTEX.x);
	float large = length(b.xz - a.xz);
	float travers = VERTEX.z + (VERTEX.z * 2.0 - 1.0) * DEHORS / max(large, 0.1);
	vec3 p = mix(a, b, travers);
	moitie = (1.0 - abs(travers * 2.0 - 1.0)) * large * 0.5;
	float bosse = max(1.0 - abs(travers * 2.0 - 1.0), 0.0);
	p.y += mix(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w, VERTEX.x) * bosse;
	float h = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, VERTEX.x);
	float w = part * part;
	float brule = smoothstep(0.0, 0.4, temps - h);
	float dome = smoothstep(0.0, 0.3, bosse);
	haut = mottes(p.xz);
	// Il se bombe ; en feu, le milieu s'affaisse et les lèvres restent.
	float levres = smoothstep(0.05, 0.4, bosse) * (1.0 - smoothstep(0.45, 0.9, bosse) * brule);
	float monte = leve_m * w * (0.12 + 0.95 * haut) * mix(dome, levres * 0.5, brule);
	monte += 0.05 * w * (1.0 - brule) * sin(TIME * 37.0 + p.x * 7.0 + p.z * 9.0) * dome * haut;
	p.y += 0.06 + monte;
	p.xz += (vec2(haut, textureLod(bruit, p.zx * 0.21, 0.0).r) - 0.5) * 0.5 * w * dome;
	monde = p;
	dans = vec3(moitie, p.x + p.z, h);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz * 0.99;
}

void fragment() {
	float pixel = max(length(dFdx(monde.xz)), length(dFdy(monde.xz)));
	float w = part * part;
	float t = temps - dans.z;
	float brule = smoothstep(0.0, 0.3, t);
	vec4 gros = texture(bruit, monde.xz * 0.12);
	vec4 moyen = texture(bruit, monde.xz * 0.31 + 0.2);
	vec4 fin = texture(bruit, monde.xz * 1.1);
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = n.z < 0.0 ? -n : n;
	vec3 sol = texture(terre, monde.xz * 0.3 + monde.y * 0.2).rgb * teinte_terre * (0.6 + 0.7 * fin.r);
	vec3 gazon = mix(texture(herbe, monde.xz * 0.25).rgb * teinte_herbe, seche * (0.6 + 0.8 * fin.r), smoothstep(0.0, 0.5, w));
	float nue = smoothstep(0.62, 0.3, haut + 0.25 * fin.r - 0.3 * w);
	sol = mix(gazon, sol, max(nue, smoothstep(0.3, 1.0, w) * 0.6));
	float noir = max(smoothstep(0.75, 0.35, moyen.r + 0.5 - 0.6 * w), brule);
	sol = mix(sol, suie * (0.6 + 1.2 * fin.r), noir * 0.9);
	// Les fentes entre les mottes, d'abord au milieu.
	float creux = smoothstep(0.62, 0.85, moyen.b) + 0.7 * smoothstep(0.7, 0.88, gros.b);
	float coeur = smoothstep(0.1, 1.6, moitie);
	float ici = creux * w * w * (0.35 + 1.2 * coeur) * smoothstep(-0.3, 0.3, moitie);
	float feu = brule * force * smoothstep(-0.2, 0.4, moitie) * (0.12 + 0.8 * coeur * moyen.b + 0.8 * creux * smoothstep(0.3, 0.65, gros.r));
	feu *= 0.7 + 0.6 * texture(bruit, monde.xz * 0.2 - vec2(TIME * 0.15, TIME * 0.1)).r;
	float chaud = (ici + feu) / (1.0 + 0.7 * (ici + feu));  // trop fort, la couleur vire au blanc
	vec3 lueur = mix(braise, vive, clamp(chaud * 0.7 - 0.4, 0.0, 1.0)) * chaud;
	vec4 maille = texture(bruit, monde.xz * 0.052 + 0.045 * vec2(gros.r, moyen.r) + 0.012 * fin.rb);
	float bord = bord_brise(moitie, maille, moyen.b);
	float a = gagne_l_herbe(bord, moyen.r + gros.r - 0.95) * smoothstep(0.0, 0.1, part);
	a = max(a * mix(smoothstep(0.0, 0.25, w + 0.2 * haut), 1.0, brule), 0.0);
	float avant = a;
	poser_le_bord(bord, dans.y * 1.3, maille.g * 0.85 + (moyen.b - 0.45) * 0.22, monde.xz, pixel, lueur, a);
	ALBEDO = sol * avant / max(a, 0.001);
	EMISSION = lueur * 1.1;
	ALPHA = a * mix(1.0, force, brule);
}
