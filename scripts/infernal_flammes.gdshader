shader_type spatial;
// Une flamme de l'infernal : un carré debout, planté dans une fente, qui tourne vers la caméra
// sans jamais se coucher. L'image est une vraie simulation (unity_labs/flamme_16x4), dont on ne
// garde que l'intensité : la couleur vient de sa fiche. Plusieurs se croisent : ça fait le volume.
// INSTANCE_CUSTOM : départ dans la boucle, vigueur, penchée par sa marche (x et z).
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D images : filter_linear_mipmap, repeat_disable;
uniform vec3 bord = vec3(0.05, 0.4, 0.02);
uniform vec3 milieu = vec3(0.3, 1.0, 0.1);
uniform vec3 coeur = vec3(0.9, 1.0, 0.75);
uniform float eclat = 1.6;
uniform float vers_l_oeil_m = 0.18;  // sinon la roche coupe le pied de la flamme

uniform float trop_pres_m = 3.0;     // elles couvriraient l'écran

const vec2 CASES = vec2(16.0, 4.0);
const vec2 DEBUT = vec2(0.0156, 0.0938);  // au-delà, aucune des 64 images n'a de feu : ne pas dessiner ce vide
const vec2 FIN = vec2(0.9844, 0.9766);
const float IMAGES_PAR_S = 30.0;

varying flat float image;
varying flat float vigueur;

void vertex() {
	UV = mix(DEBUT, FIN, UV);
	vec3 pied = MODEL_MATRIX[3].xyz;
	float haut = length(MODEL_MATRIX[1].xyz);
	float large = length(MODEL_MATRIX[0].xyz);
	vec3 vers = CAMERA_POSITION_WORLD - pied;
	vec3 cote = normalize(cross(vec3(0.0, 1.0, 0.0), vers) + vec3(0.0001, 0.0, 0.0));
	float h = 1.0 - UV.y;
	image = mod(TIME * IMAGES_PAR_S * (0.8 + 0.5 * INSTANCE_CUSTOM.x) + INSTANCE_CUSTOM.x * 64.0, 64.0);
	float efface = smoothstep(trop_pres_m * 0.6, trop_pres_m, length(vers));
	vigueur = INSTANCE_CUSTOM.y * efface;
	haut *= step(0.01, efface);
	large *= step(0.01, efface);
	float sens = fract(INSTANCE_CUSTOM.x * 7.0) < 0.5 ? -1.0 : 1.0;  // une sur deux est retournée
	vec3 montee = vec3(INSTANCE_CUSTOM.z, 1.0, INSTANCE_CUSTOM.w);
	vec3 ici = pied + cote * (UV.x - 0.5) * sens * large + (montee * h - vec3(0.0, 0.08, 0.0)) * haut + normalize(vers) * vers_l_oeil_m;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(ici, 1.0)).xyz;
}

float lire(float n, vec2 uv) {
	vec4 t = texture(images, (vec2(mod(n, CASES.x), floor(n / CASES.x)) + clamp(uv, vec2(0.02), vec2(0.98))) / CASES);
	return max(t.r, t.g) * t.a;
}

void fragment() {
	float n = floor(image);
	float f = mix(lire(n, UV), lire(mod(n + 1.0, 64.0), UV), fract(image));
	float chaud = f * mix(0.75, 1.15, vigueur);
	vec3 teinte = mix(bord, milieu, smoothstep(0.08, 0.45, chaud));
	teinte = mix(teinte, coeur, smoothstep(0.55, 0.98, chaud));
	float la = smoothstep(0.03, 0.30, chaud) * smoothstep(0.0, 0.08, vigueur);
	ALBEDO = teinte * eclat * la;
	ALPHA = la * 0.45;  // le reste s'ajoute à ce qu'il y a derrière, comme une vraie lumière
}
