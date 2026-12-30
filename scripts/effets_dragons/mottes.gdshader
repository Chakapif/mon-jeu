// La croûte du sol, en morceaux épais : herbe dessus, terre et racines sur les côtés. Ils se
// soulèvent pendant l'annonce ; au coup, ils sont projetés ou retombent de travers, puis
// s'enfoncent. CUSTOM0 : milieu du morceau, tirage. UV.y : 1 sur les côtés et dessous.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "terre.gdshaderinc"

uniform sampler2D herbe : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_herbe : source_color = vec3(1.0);
uniform vec3 teinte_terre : source_color = vec3(1.0);
uniform vec3 suie : source_color = vec3(0.02, 0.017, 0.015);
uniform vec3 braise : source_color = vec3(0.82, 0.34, 0.11);
uniform float roussit = 1.0;
uniform float brule_apres = 1.0;
uniform float couve = 1.0;
uniform float levees = 0.4;
uniform float leve_m = 0.3;
uniform float penche = 0.45;
uniform float tremble = 0.4;
uniform float projette = 0.0;   // vitesse de départ au coup, en m/s ; 0 : ils retombent
uniform float pose_s = 3.0;     // retombés, ils restent ce temps, puis s'enfoncent

varying vec3 repos;
varying float loin;
varying float dessous;
varying float sorti;

mat3 tourner(vec3 axe, float a) {
	float c = cos(a);
	float s = sin(a);
	float o = 1.0 - c;
	return mat3(
		vec3(o * axe.x * axe.x + c, o * axe.x * axe.y + axe.z * s, o * axe.x * axe.z - axe.y * s),
		vec3(o * axe.x * axe.y - axe.z * s, o * axe.y * axe.y + c, o * axe.y * axe.z + axe.x * s),
		vec3(o * axe.x * axe.z + axe.y * s, o * axe.y * axe.z - axe.x * s, o * axe.z * axe.z + c));
}

void vertex() {
	vec3 centre = CUSTOM0.xyz;
	float a = CUSTOM0.w;
	float b = fract(a * 13.7);
	float c = fract(a * 29.3);
	loin = loin_de_lui(centre.xz);
	float leve = step(fract(a * 3.77), levees);
	float libre = leve * lache(loin, a);
	repos = VERTEX;
	dessous = -VERTEX.y;
	vec3 axe = normalize(vec3(b - 0.5, 0.0, c - 0.5) + vec3(0.001, 0.0, 0.0));
	vec2 vers = centre.xz - origine;
	vec2 sens = vers / max(length(vers), 0.01);
	float secousse = sin(TIME * mix(26.0, 45.0, b) + a * 60.0) * tremble * part * tient();
	float angle = libre * penche * mix(0.3, 1.0, c) + secousse * 0.05;
	float bientot = smoothstep(0.7, 1.0, part) * tient();
	float monte = libre * leve_m * mix(0.3, 1.0, b * b) * (1.0 + 1.2 * bientot) + secousse * 0.03;
	vec2 file = vec2(0.0);
	float t = passe_a(loin);
	if (t > 0.0 && leve > 0.5) {
		if (projette > 0.0) {
			// Lancé vers le dehors, il retombe une fois et y reste.
			float v = projette * mix(0.45, 1.0, c);
			float vol = 2.0 * v / 14.0;
			float u = min(t, vol);
			monte += v * u - 7.0 * u * u;
			file = sens * u * mix(0.6, 3.2, b);
			angle += u * mix(2.0, 6.0, b) * (c > 0.5 ? 1.0 : -1.0);
			monte = max(monte, 0.05 + 0.1 * b);
		} else {
			float tombe = smoothstep(0.0, 0.25, t);
			monte = mix(monte, 0.05 + 0.08 * b, tombe);
			angle = mix(angle, penche * 0.35 * (c - 0.3), tombe);
		}
		float fin = pose_s * mix(0.7, 1.0, c);
		monte -= 0.9 * smoothstep(fin, fin + 1.4, t);
	}
	mat3 r = tourner(axe, angle);
	vec3 v = r * ((VERTEX - centre) * 0.95);
	NORMAL = r * NORMAL;
	float sol = relever(centre.xz + file).r;
	sorti = max(libre, step(0.0, t) * leve);
	VERTEX = centre + v + vec3(file.x, sol + monte + mix(-1.4, 0.0, step(0.01, libre)), file.y);
	VERTEX.y -= 3.0 * (1.0 - step(0.5, au_sec(relever(centre.xz).r)));
}

void fragment() {
	float w = travail_a(loin);
	float t = passe_a(loin);
	float frappe = smoothstep(0.0, 0.05, t) * brule_apres;
	vec4 n = texture(bruit, repos.xz * 0.6 + repos.y);
	float grain = texture(bruit, repos.xz * 1.9).b;
	vec3 dessus = texture(herbe, repos.xz * 0.25).rgb * teinte_herbe * mix(0.55, 1.35, grain);
	vec3 flanc = texture(terre, vec2(repos.x + repos.z, repos.y * 1.6) * 0.4).rgb * teinte_terre * (0.35 + 1.1 * n.r);
	float brule = max(roussit * smoothstep(0.9, 0.35, n.r + 0.5 - w), frappe);
	dessus = mix(dessus, vec3(0.42, 0.31, 0.13) * (0.5 + n.r), roussit * smoothstep(0.1, 0.5, w) * 0.7);
	dessus = mix(dessus, suie * (1.0 + 2.5 * n.b), brule * 0.85);
	float arete = (1.0 - smoothstep(0.0, 0.03 + 0.12 * grain, UV.x)) * (1.0 - UV.y);
	ALBEDO = mix(mix(dessus, flanc * 1.3, arete), flanc * mix(1.0, 0.6, frappe), UV.y);
	ROUGHNESS = 1.0;
	// La braise d'en dessous lèche les flancs.
	float lueur = couve * w * w * tient() + 1.4 * chaud_a(loin);
	EMISSION = braise * lueur * (UV.y * smoothstep(0.05, 0.5, dessous) * (0.35 + n.b) + 0.5 * arete * n.g);
}
