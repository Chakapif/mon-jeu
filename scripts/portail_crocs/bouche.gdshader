shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Ce qu'on voit entre les crocs : le vide et ses étoiles (feu : 0), ou une fournaise sombre
// sous la roche (feu : 1). Le passage est une ogive, large au sol ; il s'ouvre par le milieu.

uniform sampler2D fumee : filter_linear_mipmap, repeat_enable;   // deux nuages, un par couleur
uniform vec2 passage = vec2(2.5, 3.5);   // demi-largeur, demi-hauteur
uniform float feu = 0.0;
uniform float ouverture : hint_range(0.0, 1.0) = 1.0;
uniform vec3 fente : source_color = vec3(0.7, 0.4, 1.0);
uniform vec3 coeur : source_color = vec3(0.9, 0.8, 1.0);
uniform vec3 autour : source_color = vec3(0.4, 0.2, 0.6);
uniform vec3 fond : source_color = vec3(0.0);

varying vec3 ici;
varying vec3 oeil;

void vertex() {
	ici = VERTEX;
	oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float etoiles(vec2 p) {
	vec2 k = floor(p);
	vec3 h = fract(sin(vec3(dot(k, vec2(127.1, 311.7)), dot(k, vec2(269.5, 183.3)), dot(k, vec2(419.2, 371.9)))) * 43758.5453);
	vec2 f = fract(p) - 0.5 - (h.xy - 0.5) * 0.7;
	return step(0.66, h.z) * exp(-dot(f, f) * 420.0) * (h.z - 0.4) * 1.8;
}

void fragment() {
	float haut = passage.y * 2.0;
	vec2 p = vec2(ici.x, ici.y + haut * 0.575);          // le quadrilatère est posé au sol
	float t = TIME;
	vec2 n = texture(fumee, p * 0.10 + vec2(t * 0.012, -t * 0.020)).rg;
	vec2 m = texture(fumee, p * 0.19 + (n - 0.5) * 0.35 - vec2(t * 0.008, t * 0.045)).rg;
	float part = clamp(p.y / haut, 0.0, 1.0);
	float bord = abs(p.x) - passage.x * 0.96 * sqrt(1.0 - pow(part, 1.7)) + (n.r - 0.5) * passage.x * 0.30;
	bord = max(bord, p.y - haut) + (1.0 - ouverture) * passage.x * 1.3;
	float dedans = -bord / passage.x;                    // 0 au bord, près de 1 au milieu
	vec3 d = ici - oeil;
	vec2 loin = clamp(d.xy / max(abs(d.z), 0.4), -1.5, 1.5);

	vec3 vide = coeur * (etoiles((p + loin * 1.5) * 1.6) + etoiles((p + loin * 3.5) * 1.1 + 7.0));
	vide += autour * smoothstep(0.50, 0.85, m.r * 0.6 + n.g * 0.5) * smoothstep(0.9, 0.1, dedans) * 1.3;
	vide += autour * exp(-dedans * 5.5) + fente * exp(-dedans * 30.0) * (0.6 + 1.6 * smoothstep(0.4, 0.7, m.g));

	float bas = exp(-part * 4.2);
	float flamme = m.r * 0.65 + m.g * 0.35;
	vec3 four = fond * (0.15 + 1.1 * n.r * n.r);
	four += fente * (smoothstep(0.46, 0.72, flamme) * (bas * 1.1 + 0.06) + 0.22 * bas * n.r);
	four += coeur * pow(smoothstep(0.58, 0.78, flamme), 2.0) * bas * 0.8;
	four += fente * exp(-dedans * 8.0) * 0.8 * smoothstep(0.35, 0.65, n.g);

	float plein = smoothstep(0.02, -0.03, bord / passage.x);
	float lueur = exp(-max(bord, 0.0) / passage.x * 3.5) * 0.30 * ouverture;
	ALBEDO = mix(fente, mix(vide, four, feu), plein);
	// Le bord du plan ne doit pas se voir.
	lueur *= smoothstep(1.5, 1.1, abs(p.x) / passage.x) * smoothstep(1.15, 1.02, p.y / haut);
	ALPHA = mix(lueur, 1.0, plein) * smoothstep(0.0, 0.06, ouverture);
}
