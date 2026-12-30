// Ce que la rafale emporte : de longues traînées de poussière, transparentes, couchées dans le
// sens du vent. Leur tête court avec le front ; contre un mur, elles giclent et se défont.
// Un ruban par instance (UV.x : 0 au bout, 1 à la tête) ; INSTANCE_CUSTOM : angle en radians,
// où un mur l'arrête (mètres), deux tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 poudre : source_color = vec3(0.62, 0.58, 0.50);
uniform float front = 0.0;
uniform float vitesse = 14.0;
uniform float hauteur = 6.0;
uniform float portee = 34.0;

varying float vif;
varying float cote;
varying float metres;
varying float tirage;

vec3 ou(vec4 t, float r, float grandi, float bute) {
	float haut = hauteur * mix(0.03, 0.95, pow(fract(t.w * 13.7), 1.6)) * grandi
			+ 0.3 * sin(r * 0.45 + t.z * 40.0 - TIME * 5.0) * smoothstep(0.0, 6.0, r);
	return vec3(cos(t.x) * r, max(haut, 0.1) + 5.0 * bute * fract(t.z * 7.0), sin(t.x) * r);
}

void vertex() {
	vec4 t = INSTANCE_CUSTOM;
	float grandi = 0.35 + 0.65 * smoothstep(0.0, 9.0, front);
	float bute = max(front - t.y, 0.0) / vitesse;
	float long = mix(4.0, 12.0, t.w) * grandi;
	float tete = min(front, t.y - 0.4) + mix(-2.5, 0.6, t.z);
	float r = max(tete - long * (1.0 - UV.x), 0.0);
	vec3 ici = (MODELVIEW_MATRIX * vec4(ou(t, r, grandi, bute), 1.0)).xyz;
	vec3 apres = (MODELVIEW_MATRIX * vec4(ou(t, r + 0.2, grandi, bute), 1.0)).xyz;
	vec3 travers = normalize(cross(apres - ici, ici) + vec3(0.0001));
	cote = UV.y * 2.0 - 1.0;
	metres = r;
	tirage = t.z;
	float large = max(mix(0.10, 0.55, pow(fract(t.z * 3.1), 1.5)), 0.002 * length(ici));
	vif = smoothstep(0.0, 0.75, UV.x) * (1.0 - smoothstep(0.88, 1.0, UV.x)) * step(0.5, front)
		* (1.0 - smoothstep(0.05, 0.6, bute)) * (1.0 - smoothstep(portee, portee + 10.0, front))
		* smoothstep(1.5, 5.0, length(ici));
	POSITION = PROJECTION_MATRIX * vec4(ici + travers * cote * large, 1.0);
}

void fragment() {
	// Effilochée : du grain qui file, pas un ruban plein.
	float n = texture(bruit, vec2(metres * 0.09 - TIME * 0.9 + tirage, cote * 0.12 + tirage * 7.0)).r;
	float fin = texture(bruit, vec2(metres * 0.05 - TIME * 0.6, cote * 0.45 + tirage * 3.0)).b;
	float a = (1.0 - cote * cote) * vif * smoothstep(0.25, 0.75, n * 0.6 + fin * 0.5) * 0.6;
	ALBEDO = poudre * (0.6 + 0.6 * fin) * a;
	ALPHA = a * 0.8;
}
