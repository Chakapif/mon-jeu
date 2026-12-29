// Les fissures que chaque moment du combat laisse ouvertes dans le dos de Cethiel : un bord brûlé, une
// entaille, la braise au fond. Dessinées sur sa peau même, dans le repère de l'os qui porte chacune :
// elles suivent ses gestes sans glisser. Une passe de plus sur sa matière (dos_fendu.gd) ; hors des
// fissures, rien n'est peint.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
// Du repère de la peau à celui de chaque fissure, en mètres : x en travers, y le long, z vers dehors.
uniform vec4 vers_x[4];
uniform vec4 vers_y[4];
uniform vec4 vers_z[4];
uniform vec4 ouvertes = vec4(0.0);  // de 0 à 1
uniform float long_m = 0.8;
uniform float large_m = 0.16;
uniform float fond_m = 0.45;        // la peau peut être à cette distance du point donné
uniform float creux_m = 0.14;       // la braise paraît à cette profondeur
uniform vec3 brule : source_color = vec3(0.03, 0.022, 0.02);
uniform vec3 braise : source_color = vec3(0.82, 0.34, 0.11);
uniform vec3 vive : source_color = vec3(1.0, 0.7, 0.28);

const float BORD_M = 0.07;

varying vec3 peau;
varying vec3 dehors;
varying vec3 regard;

void vertex() {
	peau = VERTEX;
	dehors = NORMAL;
	regard = VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// Mètres jusqu'au bord de l'entaille, négatif dedans : une ligne brisée, et deux éclats de côté.
float entaille(vec2 p, float ouverte, float tirage) {
	float v = p.y / (long_m * 0.5);
	vec4 gros = textureLod(bruit, vec2(p.y * 0.55 + tirage, tirage * 3.1), 0.0);
	vec4 fin = textureLod(bruit, vec2(p.y * 2.3 + tirage * 7.0, tirage), 0.0);
	float ligne = (gros.r - 0.45) * 0.36 + (fin.b - 0.45) * 0.09;
	float large = large_m * 0.5 * ouverte * max(1.0 - v * v, 0.0) * (0.55 + fin.r);
	float d = abs(p.x - ligne) - large + 0.12 * max(abs(v) - 1.0, 0.0);
	for (int k = 0; k < 2; k++) {
		float cote = k == 0 ? 1.0 : -1.0;
		float t = p.y - cote * long_m * 0.12;
		float bout = clamp(t * cote / (long_m * 0.28), 0.0, 1.0);
		float eclat = abs(p.x - ligne - cote * abs(t) * 0.75 - (fin.g - 0.45) * 0.07) - large_m * 0.13 * ouverte * (1.0 - bout);
		d = min(d, t * cote > 0.0 && bout < 1.0 ? eclat : 1.0);
	}
	return d;
}

void fragment() {
	float d = 1.0;
	vec2 place = vec2(0.0);
	float ici = 0.0;
	float tirage = 0.0;
	vec4 q = vec4(peau, 1.0);
	for (int i = 0; i < 4; i++) {
		if (ouvertes[i] < 0.01) {
			continue;
		}
		vec3 l = vec3(dot(vers_x[i], q), dot(vers_y[i], q), dot(vers_z[i], q));
		if (abs(l.x) > long_m * 0.5 || abs(l.y) > long_m * 0.6 || abs(l.z) > fond_m || dot(vers_z[i].xyz, dehors) <= 0.0) {
			continue;
		}
		float t = float(i) * 0.37 + 0.13;
		float a = entaille(l.xy, ouvertes[i], t);
		if (a < d) {
			d = a;
			tirage = t;
			ici = ouvertes[i];
			// Le fond glisse sous le bord quand la caméra tourne : l'entaille a une profondeur.
			vec3 vers = vec3(dot(vers_x[i].xyz, regard), dot(vers_y[i].xyz, regard), dot(vers_z[i].xyz, regard));
			place = l.xy + vers.xy / max(-vers.z, 0.35 * length(vers)) * creux_m;
		}
	}
	float bord = BORD_M * ici;
	if (d >= bord) {
		discard;
	}
	float dedans = smoothstep(0.012, -0.022, d);
	vec4 feu = textureLod(bruit, place * 0.9 + vec2(tirage, TIME * 0.02), 0.0);
	vec4 grain = textureLod(bruit, place * 2.7 - vec2(TIME * 0.03, tirage), 0.0);
	// Vu de biais, le fond passe derrière la paroi : elle reste noire.
	float fond = smoothstep(0.02, -0.03, entaille(place, ici, tirage));
	float chaud = fond * smoothstep(0.25, 0.7, feu.r * 0.6 + grain.b * 0.5) * (0.85 + 0.2 * sin(TIME * 2.3 + tirage * 20.0));
	vec3 couleur = mix(brule, braise, smoothstep(0.0, 0.5, chaud)) + vive * smoothstep(0.55, 1.0, chaud) * 0.9;
	ALBEDO = mix(brule, couleur, dedans);
	ALPHA = max(smoothstep(bord, 0.0, d) * (0.65 + 0.35 * grain.r), dedans) * smoothstep(0.0, 0.2, ici);
}
