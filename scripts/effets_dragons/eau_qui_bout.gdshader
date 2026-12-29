// Le mur de feu posé sur l'eau : elle frémit, puis bout à gros bouillons, puis retombe. Mêmes
// tuiles que sillon.gdshader (mur.gd) et même bord : là où il passe, l'eau brûle.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert, skip_vertex_transform, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float part = 0.0;       // l'annonce, de 0 à 1
uniform float temps = -10.0;    // secondes depuis le premier feu ; négatif : pas encore
uniform float force = 1.0;      // 1 : elle bout ; 0 : elle est retombée
float tient() { return force; }
#include "res://scripts/effets_zone/annonces/lisere.gdshaderinc"
#include "bord.gdshaderinc"

uniform vec3 eau : source_color = vec3(0.12, 0.27, 0.3);
uniform vec3 ecume : source_color = vec3(0.8, 0.88, 0.85);
uniform float bouillon_m = 0.4;

const float DEHORS = 0.6;

varying vec3 monde;
varying float moitie;   // mètres jusqu'au bord exact ; négatif dehors
varying float bout;     // 0 : elle frémit ; 1 : elle bout

vec2 hasard(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5);
}

// Des bulles qui gonflent puis crèvent. x : le dos de la bulle ; y : l'écume de son bord.
vec2 bulles(vec2 p, float par_m, float vitesse, float combien) {
	vec2 g = floor(p * par_m);
	vec2 h = hasard(g);
	float t = TIME * vitesse * (0.6 + 0.8 * h.x) + h.y * 9.0;
	vec2 ou = 0.5 + 0.24 * (hasard(g + floor(t) * 7.0) - 0.5) * 2.0;
	float vie = fract(t);
	float r = 0.06 + 0.2 * sqrt(vie);
	float d = length(fract(p * par_m) - ou);
	float la = step(hasard(g + floor(t) * 3.0).x, combien);
	float tient_encore = 1.0 - smoothstep(0.75, 1.0, vie);
	return la * vec2(smoothstep(r, r * 0.3, d) * tient_encore, smoothstep(0.07, 0.0, abs(d - r)) * (0.4 + 0.6 * vie) * (1.0 - smoothstep(0.9, 1.0, vie)));
}

void vertex() {
	vec3 a = mix(MODEL_MATRIX[0].xyz, MODEL_MATRIX[2].xyz, VERTEX.x);
	vec3 b = mix(MODEL_MATRIX[1].xyz, MODEL_MATRIX[3].xyz, VERTEX.x);
	float large = length(b.xz - a.xz);
	float travers = VERTEX.z + (VERTEX.z * 2.0 - 1.0) * DEHORS / max(large, 0.1);
	vec3 p = mix(a, b, travers);
	moitie = (1.0 - abs(travers * 2.0 - 1.0)) * large * 0.5;
	bout = smoothstep(0.0, 0.8, temps - mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, VERTEX.x)) * force;
	// De gros bouillons qui se poussent, plats au bord : il reste lisible.
	float gros = textureLod(bruit, p.xz * 0.16 + vec2(TIME * 0.21, -TIME * 0.17), 0.0).r;
	float vif = textureLod(bruit, p.zx * 0.31 - vec2(TIME * 0.33, TIME * 0.26), 0.0).b;
	float bosse = smoothstep(0.35, 0.8, gros * 0.55 + vif * 0.45);
	p.y += 0.05 + (0.04 * part + bouillon_m * 1.6 * bout * bosse) * smoothstep(0.0, 0.9, moitie);
	monde = p;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz * 0.995;
}

void fragment() {
	float pixel = max(length(dFdx(monde.xz)), length(dFdy(monde.xz)));
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = n.z < 0.0 ? -n : n;
	vec4 gros = texture(bruit, monde.xz * 0.12);
	vec4 moyen = texture(bruit, monde.xz * 0.31 + 0.2);
	vec4 maille = texture(bruit, monde.xz * 0.052 + 0.045 * vec2(gros.r, moyen.r));
	// Pendant l'annonce, de petites bulles, de plus en plus serrées ; puis de grosses par-dessus.
	vec2 petites = bulles(monde.xz, 2.6, 1.1 + bout, max(0.55 * part * force, bout));
	vec2 grosses = bulles(monde.xz + 0.37, 0.95, 1.3, bout);
	float remous = smoothstep(0.42, 0.75, texture(bruit, monde.xz * 0.45 + vec2(TIME * 0.23, -TIME * 0.31)).g) * bout;
	float mousse = clamp(petites.y * 0.7 + petites.x * 0.25 + grosses.y + grosses.x * 0.35 + remous * 0.55, 0.0, 1.0);
	float dedans = smoothstep(-0.1, 0.35, moitie);
	float a = dedans * max(max(0.16 * part, 0.62 * bout) * force, mousse * 0.85 * max(part * force, bout));
	vec3 couleur = mix(eau, ecume, mousse);
	float bord = bord_brise(moitie, maille, moyen.b);
	vec3 lueur = vec3(0.0);
	float avant = a;
	poser_le_bord(bord, (monde.x + monde.z) * 1.3, maille.g * 0.85 + (moyen.b - 0.45) * 0.22, monde.xz, pixel, lueur, a);
	ALBEDO = couleur * avant / max(a, 0.001);
	ROUGHNESS = 0.35;
	SPECULAR = 0.35;
	EMISSION = lueur * 1.1;
	ALPHA = clamp(a, 0.0, 1.0);
}
