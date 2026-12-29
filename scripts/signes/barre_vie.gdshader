shader_type spatial;
// Barre de vie des ennemis en fer (carte d'essai) : la même que barre_vie_ennemi.gdshader,
// un seul quad opaque qu'un mur masque, avec un cadre de fer pointu et du sang mat.
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled;

uniform float ratio : hint_range(0.0, 1.0) = 1.0;
uniform vec3 couleur_fond : source_color = vec3(0.15, 0.1, 0.1);
uniform vec3 couleur_vie : source_color = vec3(0.78, 0.16, 0.16);
uniform float proportion = 8.33;  // largeur sur épaisseur, avant de l'affiner
// Plus fine que l'ancienne, et de près elle cesse de grandir à l'écran : trois ennemis côte à
// côte gardent chacun la leur.
const vec2 FINE = vec2(0.82, 0.58);
const float PLEINE_M = 12.0;  // à cette distance et au-delà, sa vraie taille
const float AU_MOINS = 0.35;

varying float allonge;  // largeur sur épaisseur, celle qu'on voit

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float loin = -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
	VERTEX.xy *= FINE * clamp(loin / PLEINE_M, AU_MOINS, 1.0);
	allonge = proportion * FINE.x / FINE.y;
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	vec4 h = fract(sin(vec4(i.x + i.y * 57.0, i.x + 1.0 + i.y * 57.0, i.x + (i.y + 1.0) * 57.0, i.x + 1.0 + (i.y + 1.0) * 57.0)) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	float haut = abs(UV.y - 0.5) * 2.0;
	float bout = min(UV.x, 1.0 - UV.x) * allonge;  // en épaisseurs de barre
	if (bout < haut * 0.55) {
		discard;  // les deux bouts finissent en pointe
	}
	float dedans = min(1.0 - haut, (bout - haut * 0.55) * 1.2);
	// De loin, le cadre serait plus fin qu'un pixel : il s'efface au profit de la vie.
	float cadre = 1.0 - smoothstep(0.20, 0.30, dedans);
	float usure = grain(UV * vec2(allonge, 1.0) * 5.0);
	vec3 fer = mix(vec3(0.24, 0.25, 0.27), vec3(0.045, 0.045, 0.05), smoothstep(0.1, 0.9, UV.y)) * (0.7 + 0.6 * usure);
	// La vie, exacte entre les deux cadres : pleine à 1, vide à 0.
	float marge = 0.42 / allonge;
	float part = (UV.x - marge) / (1.0 - 2.0 * marge);
	float relief = 1.12 - 0.75 * smoothstep(0.25, 0.85, UV.y);
	vec3 sang = couleur_vie * 0.82 * relief * (0.82 + 0.36 * grain(UV * vec2(allonge, 1.0) * vec2(1.6, 2.5)));
	vec3 vide = couleur_fond * 0.35;
	ALBEDO = mix(part < ratio ? sang : vide, fer, cadre);
}
