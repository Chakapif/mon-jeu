// Ce que partagent flammes.gdshader (fondues) et flammes_decoupees.gdshader (« DECOUPEES »).
#include "nuee.gdshaderinc"

uniform sampler2D planche : source_color, filter_linear_mipmap, repeat_disable;  // 16 × 4 images
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0, 0.36, 0.09);
uniform vec3 coeur : source_color = vec3(1.0, 0.8, 0.42);
uniform float teinter = 0.45;
uniform float energie = 1.5;
uniform float couvre = 0.4;    // ce qu'elle cache derrière elle ; plus haut, elle garde mieux sa couleur
uniform vec3 vent = vec3(0.5, 0.0, 0.25);
uniform float pres_m = 8.0;    // plus près de la caméra que cela, elle s'efface : on voit le combat, pas un rideau

#ifdef DECOUPEES
uniform float seuil = 0.3;       // en dessous, rien n'est peint
uniform vec2 loin_m = vec2(14.0, 40.0);  // entre ces distances, de moins en moins de flammes…
uniform float garde_loin = 0.4;  // … jusqu'à cette part, plus larges d'autant
#endif

varying float image;
varying float ici;
varying float tirage;
varying float clarte;

void vertex() {
	vec3 y = MODEL_MATRIX[1].xyz;
	tirage = INSTANCE_CUSTOM.x;
	float t = vecu(y.x, y.y, tirage);
	float k = clamp(t / y.y, 0.0, 1.0);
	// Elle jaillit, danse, faiblit, puis meurt.
	float vive = t < 0.0 ? 0.0 : smoothstep(0.0, 0.12 / max(y.y, 0.12), k) * (1.0 - 0.45 * k) * (1.0 - smoothstep(0.75, 1.0, k));
	vive *= 1.0 + 0.12 * sin(t * 19.0 + tirage * 30.0);
	vec3 vers = INV_VIEW_MATRIX[2].xyz;
	vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), vers));
	float sens = fract(tirage * 5.0) > 0.5 ? 1.0 : -1.0;
#ifdef DECOUPEES
	float recul = smoothstep(loin_m.x, loin_m.y, distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz));
	float garde = mix(1.0, garde_loin, recul);
	vive *= step(fract(tirage * 7.13), garde);
	sens *= inversesqrt(garde);
#endif
	vec2 p = vec2(VERTEX.x * sens * INSTANCE_CUSTOM.w, VERTEX.y + 0.45) * y.z * vive;
	vec3 ou = MODEL_MATRIX[3].xyz + cote * p.x + vec3(0.0, p.y, 0.0);
	ou += vent * p.y * (0.6 + 0.6 * sin(t * 4.0 + tirage * 20.0));
	vec3 vue = (VIEW_MATRIX * vec4(ou, 1.0)).xyz;
	VERTEX = vue * 0.985;
	clarte = mix(0.4, 1.25, fract(tirage * 11.3));
	image = mod(tirage * 64.0 + t * 26.0, 64.0);
	ici = smoothstep(0.0, 0.25, vive) * smoothstep(0.7, 2.0, -vue.z)
			* smoothstep(pres_m * 0.4, max(pres_m, 0.01), -(VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).z);
	VERTEX *= step(0.002, ici);  // invisible : rien à peindre
}

vec4 lire(float n, vec2 uv) {
	n = mod(floor(n), 64.0);
	return texture(planche, (uv + vec2(mod(n, 16.0), floor(n / 16.0))) / vec2(16.0, 4.0));
}

void fragment() {
	vec4 t = mix(lire(image, UV), lire(image + 1.0, UV), fract(image));
	// Un bruit qui monte avec elle : des filets plus fins que l'image n'en a.
	vec4 n = texture(bruit, vec2(UV.x * 1.1 + tirage * 3.0, UV.y * 0.9 + tirage * 9.0 + temps * 0.8));
	// Le pied et les côtés s'y perdent : ni le sol ni l'image ne la coupe droit.
	float a = t.a * smoothstep(0.95, 0.74, UV.y + 0.16 * (n.r - 0.45)) * smoothstep(0.12, 0.2, 0.5 - abs(UV.x - 0.5));
	// Un feu passe du rouge au jaune puis au blanc. On garde ce passage, dans une autre teinte :
	// un seuil sur la lumière découperait des formes nettes.
	vec3 f = clamp(t.rgb * (1.0 + 0.7 * (n.r + n.b - 0.9)), 0.0, 1.0);
	float bas = mix(0.45, 1.0, smoothstep(0.2, 0.75, UV.y));
	vec3 couleur = mix(teinte * pow(f.r, 1.4) * 1.3 * bas, coeur, f.g * (0.45 + 0.55 * f.b) * bas);
	vec3 feu = mix(t.rgb, couleur, teinter) * clarte;
#ifdef DECOUPEES
	// Pleine ou absente : la carte graphique ne peint pas ce qu'une autre flamme cache. Le bord rougit.
	if (a * ici < seuil) {
		discard;
	}
	ALBEDO = feu * energie * mix(0.45, 1.0, smoothstep(seuil, seuil + 0.4, a * ici));
#else
	ALBEDO = feu * energie * a * ici;
	ALPHA = a * couvre * ici;
#endif
}
