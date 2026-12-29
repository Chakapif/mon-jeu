// Un éclat de roche où un signe est creusé (runes_boss.gd). Éteint, il est noir et froid ;
// allumé, la braise monte du fond du creux et gagne les fentes de la pierre autour.
shader_type spatial;

uniform sampler2D roche : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 traits[4];          // les traits du signe : x, y du début, x, y de la fin
uniform int nombre = 3;
uniform float chaud = 0.0;       // 0 : éteint ; 1 : allumé ; plus : il va partir
uniform vec3 pierre : source_color = vec3(0.62, 0.60, 0.60);
uniform vec3 braise : source_color = vec3(1.0, 0.227, 0.055);
uniform vec3 coeur : source_color = vec3(1.0, 0.54, 0.235);

const float LARGE = 0.05;        // demi-largeur du trait, en mètres
const float BORD = 0.035;        // la pente du creux
const float PROFOND = 0.05;

varying vec3 ici;
varying vec3 face;

float jusqu_au_trait(vec2 p) {
	float d = 10.0;
	for (int i = 0; i < nombre; i++) {
		vec2 a = traits[i].xy;
		vec2 b = traits[i].zw - a;
		d = min(d, length(p - a - b * clamp(dot(p - a, b) / dot(b, b), 0.0, 1.0)));
	}
	return d;
}

float creux(vec2 p) {
	return 1.0 - smoothstep(LARGE - BORD, LARGE + BORD, jusqu_au_trait(p));
}

void vertex() {
	ici = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 n = abs(face);
	vec2 uv = n.z > max(n.x, n.y) ? ici.xy : (n.x > n.y ? ici.zy : ici.xz);
	vec3 grain = texture(roche, uv * 0.8).rgb;
	float clair = dot(grain, vec3(0.333));
	float devant = smoothstep(0.55, 0.8, n.z);  // le signe est sur les deux grandes faces
	vec2 sens = vec2(face.z < 0.0 ? -1.0 : 1.0, 1.0);  // derrière aussi, il se lit à l'endroit
	vec2 p = ici.xy * sens;
	float d = jusqu_au_trait(p);
	float fond = creux(p) * devant;
	vec2 e = vec2(0.01, 0.0);
	vec2 pente = vec2(creux(p + e.xy) - creux(p - e.xy), creux(p + e.yx) - creux(p - e.yx)) / 0.02 * sens;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(face + vec3(pente * PROFOND * devant, 0.0), 0.0)).xyz);
	ALBEDO = grain * pierre * mix(1.0, 0.12, fond);
	ROUGHNESS = 0.9;
	float fentes = smoothstep(0.42, 0.18, clair) * exp(-d * 5.0) * devant;
	float autour = exp(-max(d - LARGE, 0.0) * 14.0) * 0.35 * devant;
	EMISSION = (mix(braise, coeur, smoothstep(0.6, 1.0, fond) * 0.7) * fond * 1.9 + braise * (autour + fentes * 1.4)) * chaud;
}
