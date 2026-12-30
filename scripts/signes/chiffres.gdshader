shader_type canvas_item;
// Les chiffres de dégâts en métal (scripts/signes/chiffres.gd). Un seul nœud les dessine
// tous : la couleur donnée à draw_string dit donc quoi dessiner, pas de quelle couleur.
//   rouge : la sorte, de 0 à 4 (sur 255) ; vert : 0 le métal, 1 le contour, 0,5 l'entaille.

uniform vec3 haut[5] : source_color;
uniform vec3 bas[5] : source_color;
uniform float corps[5];     // hauteur de la police, en pixels
uniform float chaud[5];     // 0 : du métal froid ; 1 : du fer qui rougeoie
uniform vec3 contour : source_color = vec3(0.03, 0.02, 0.015);

varying vec2 lieu;
varying float code;
varying float quoi;

void vertex() {
	lieu = VERTEX;
	code = COLOR.r * 255.0;
	quoi = COLOR.g;
	COLOR = vec4(1.0, 1.0, 1.0, COLOR.a);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	vec4 h = fract(sin(vec4(i.x + i.y * 57.0, i.x + 1.0 + i.y * 57.0, i.x + (i.y + 1.0) * 57.0, i.x + 1.0 + (i.y + 1.0) * 57.0)) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	int k = clamp(int(code + 0.5), 0, 4);
	if (quoi > 0.75) {
		COLOR.rgb = contour;
	} else if (quoi > 0.25) {
		// L'entaille : ce qui est clair est la braise, le reste une ombre de fumée.
		vec4 t = texture(TEXTURE, UV);
		COLOR.rgb = mix(contour, bas[k] * 0.7, t.r) + haut[k] * pow(t.r, 3.0);
	} else {
		float h = clamp(-lieu.y / (corps[k] * 0.72), 0.0, 1.0);
		float usure = grain(lieu * 0.55) * 0.6 + grain(lieu * 1.3) * 0.4;
		// Froid : la lumière vient du haut. Chaud : la braise monte et respire.
		float monte = grain(vec2(lieu.x * 0.12, lieu.y * 0.12 + TIME * 3.0));
		float part = mix(smoothstep(0.1, 0.85, h), clamp(h * 0.8 + monte * 0.45 - 0.1, 0.0, 1.0), chaud[k]);
		COLOR.rgb = mix(bas[k], haut[k], part) * mix(0.80 + 0.34 * usure, 0.94 + 0.16 * usure, chaud[k]);
	}
}
