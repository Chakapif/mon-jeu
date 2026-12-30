// La cassure d'un rocher fendu à la pioche (mineur.gd), pour les deux dessins de rochers.
// Le rocher n'est qu'une coque. Là où la moitié enlevée laisserait voir l'envers de l'autre,
// on calcule où le regard traverse la cassure, et c'est ce point qu'on dessine : une vraie
// face de pierre, à sa place et à sa profondeur, sans un triangle de plus.
//
// Le fichier qui l'inclut donne d'abord couleur_du_dehors(uv), couleur_moyenne(uv) et lueur, et
// remplit point, oeil et metres dans son vertex().
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 travers = vec3(1.0, 0.0, 0.0); // perpendiculaire à la cassure, dans le modèle
uniform float cote = 1.0; // 1 ou -1 : la moitié gardée
uniform float ech_grain = 0.55; // images de pierre par mètre
uniform float clarte = 1.7; // la pierre fraîche, plus claire que la peau du rocher

varying vec3 point;
varying flat vec3 oeil; // la caméra, dans le modèle
varying flat float metres; // par unité du modèle

// Deux axes dans le plan de la cassure : le long du sol, et vers le haut.
mat3 axes_de_la_cassure() {
	vec3 long_ = normalize(cross(travers, abs(travers.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	return mat3(long_, cross(long_, travers), travers);
}

// Ce que la cassure s'écarte d'un plan : de grandes vagues, puis des dents.
float vagues(vec2 q) {
	return 0.10 * sin(q.y * 5.0) + 0.05 * sin(q.y * 13.0) + 0.06 * sin(q.x * 4.3 + q.y * 2.1) + 0.025 * sin(q.x * 12.0 - q.y * 7.0);
}

// Positif du côté gardé.
float ecart_a_la_cassure(vec3 p, mat3 axes) {
	return (dot(p, travers) + vagues(vec2(dot(p, axes[0]), dot(p, axes[1])))) * cote;
}

float clair(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

// Le bord n'est pas une courbe lisse : le grain y mord de quelques centimètres.
float morsure(vec3 p, mat3 axes) {
	vec2 q = vec2(dot(p, axes[0]), dot(p, axes[1])) * metres;
	return (clair(texture(grain, q * 0.9).rgb) / clair(textureLod(grain, vec2(0.5), 12.0).rgb) - 1.0) * 0.05 / metres;
}

// Où le regard entre dans la moitié gardée ; p lui-même si la cassure n'est pas devant.
vec3 point_de_la_cassure(vec3 p, mat3 axes) {
	float a = 0.0;
	float b = 1.0;
	float ga = ecart_a_la_cassure(oeil, axes);
	float gb = ecart_a_la_cassure(p, axes);
	if (ga >= 0.0 || gb <= 0.0) {
		return p;
	}
	float s = 1.0;
	for (int i = 0; i < 5; i++) {
		s = mix(a, b, clamp(ga / (ga - gb), 0.02, 0.98));
		float g = ecart_a_la_cassure(mix(oeil, p, s), axes);
		if (g < 0.0) {
			a = s;
			ga = g;
		} else {
			b = s;
			gb = g;
		}
	}
	return mix(oeil, p, s);
}

// La normale de la cassure en ce point, dans le modèle : la pente des vagues, puis le relief.
vec3 normale_de_la_cassure(vec2 q, mat3 axes) {
	float e = 0.02;
	float ici = vagues(q);
	vec2 pente = vec2(vagues(q + vec2(e, 0.0)) - ici, vagues(q + vec2(0.0, e)) - ici) / e;
	vec2 bosses = texture(grain_relief, q * metres * ech_grain).xy - 0.5;
	bosses += 0.7 * (texture(grain_relief, q.yx * metres * ech_grain * 0.23).xy - 0.5);
	return normalize(-cote * (travers + axes[0] * pente.x + axes[1] * pente.y) + axes[0] * bosses.x * 1.6 - axes[1] * bosses.y * 1.6);
}

// La couleur : celle du rocher, plus claire et plus brute.
vec3 pierre_cassee(vec3 dehors, vec2 q) {
	float moyen = clair(textureLod(grain, vec2(0.5), 12.0).rgb);
	float fin = clair(texture(grain, q * metres * ech_grain).rgb) / moyen;
	float gros = clair(texture(grain, q.yx * metres * ech_grain * 0.19 + 0.3).rgb) / moyen;
	return dehors * clarte * clamp(fin, 0.45, 1.7) * mix(1.0, clamp(gros, 0.5, 1.5), 0.6);
}

float profondeur(vec4 ecran) {
	float z = ecran.z / ecran.w;
	return CLIP_SPACE_FAR < -0.5 ? z * 0.5 + 0.5 : z;
}


void fragment() {
	mat3 axes = axes_de_la_cassure();
	float ecart = ecart_a_la_cassure(point, axes) + morsure(point, axes) * cote;
	if (ecart < 0.0) {
		discard;
	}
	DEPTH = FRAGCOORD.z;
	ROUGHNESS = 1.0;
	if (FRONT_FACING) {
		vec3 dehors = couleur_du_dehors(UV);
		// La lèvre de la cassure, écaillée sur deux ou trois centimètres.
		ALBEDO = mix(dehors, couleur_moyenne(UV) * clarte, 0.7 * (1.0 - smoothstep(0.01, 0.035, ecart * metres)));
		#ifdef AVEC_RELIEF
		NORMAL_MAP = texture(relief, UV).rgb;
		NORMAL_MAP_DEPTH = 1.1;
		#endif
	} else if (!IN_SHADOW_PASS) {
		vec3 p = point_de_la_cassure(point, axes);
		vec2 q = vec2(dot(p, axes[0]), dot(p, axes[1]));
		vec4 vue = VIEW_MATRIX * MODEL_MATRIX * vec4(p, 1.0);
		ALBEDO = pierre_cassee(couleur_moyenne(UV), q);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normale_de_la_cassure(q, axes), 0.0)).xyz);
		LIGHT_VERTEX = vue.xyz;
		DEPTH = profondeur(PROJECTION_MATRIX * vue);
	}
	EMISSION = ALBEDO * lueur;
}
