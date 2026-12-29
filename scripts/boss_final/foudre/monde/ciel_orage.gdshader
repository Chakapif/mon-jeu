// Le ciel au-dessus du sanctuaire : l'orage tourne autour de lui, lentement, et un jour pâle
// tombe par son œil. Une coupole autour de la caméra. « foyers » : d'où l'orage s'allume par
// dedans, et la force de chacun ; le premier suit le grand éclair. « degage » : le tonnerre a chassé les nuages, les étoiles sont là.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D etoiles : source_color, filter_linear, repeat_enable;
uniform vec3 sombre : source_color = vec3(0.05, 0.06, 0.08);
uniform vec3 moyen : source_color = vec3(0.16, 0.18, 0.22);
uniform vec3 clair : source_color = vec3(0.42, 0.46, 0.52);
uniform vec3 horizon : source_color = vec3(0.17, 0.19, 0.24);
uniform vec3 lueur : source_color = vec3(0.72, 0.80, 1.0);
uniform vec3 centre = vec3(0.0);  // le sanctuaire
uniform float haut_m = 150.0;     // la hauteur du plafond de nuages
const int FOYERS = 4;
uniform vec4 foyers[FOYERS];
uniform vec3 violet : source_color = vec3(0.55, 0.50, 0.95);
uniform float degage = 0.0;

varying vec3 sens;

void vertex() {
	VERTEX += (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	sens = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

vec2 tourner(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	vec3 d = normalize(sens);
	float h = max(d.y, 0.0);
	// Où ce regard perce le plafond, compté depuis l'œil.
	vec2 p = (CAMERA_POSITION_WORLD.xz - centre.xz) / haut_m + d.xz / (h + 0.24);
	float r = length(p);
	// Tout tourne, plus vite près de l'œil : des bras en spirale.
	vec2 s1 = tourner(p, 0.9 * log(r + 0.35) - TIME * 0.010);
	vec2 s2 = tourner(p, 1.2 * log(r + 0.35) - TIME * 0.017);
	float gros = texture(bruit, s1 * 0.12).r;
	float bras = texture(bruit, vec2(atan(p.y, p.x) / TAU + 0.24 * log(r + 0.3) - TIME * 0.0016, r * 0.05 + 0.2)).r;
	float moyens = texture(bruit, s1 * 0.34 + gros * 0.12).g;
	float fins = texture(bruit, s2 * 0.83 + moyens * 0.10).g;
	float masse = gros * 0.42 + bras * 0.22 + moyens * 0.24 + fins * 0.12;
	// Le dessous des nuages : des ventres sombres, des creux plus clairs.
	float creux = smoothstep(0.36, 0.64, masse);
	// La même masse, lue un peu vers l'œil : le bord tourné vers lui prend le jour.
	vec2 vers = -p / max(r, 0.05) * 0.10;
	float voisin = texture(bruit, (s1 + tourner(vers, 0.9 * log(r + 0.35))) * 0.34 + gros * 0.12).g;
	float ourle = clamp((moyens - voisin) * 3.4 + 0.5, 0.0, 1.0);
	float oeil = exp(-r * r * 1.1) * smoothstep(0.25, 0.75, masse + 0.42 * exp(-r * r * 2.0));
	vec3 ciel = mix(sombre, moyen, creux * 0.65 + ourle * 0.45);
	ciel += clair * oeil * (0.5 + 0.7 * ourle);
	ciel += clair * 0.16 * exp(-r * 0.55) * ourle;

	// Au loin, le plafond se fond dans la pluie.
	float bas = 1.0 - smoothstep(0.0, 0.26, h);
	float rideau = texture(bruit, vec2(atan(d.x, d.z) * 0.9, h * 0.25 + 0.4)).r;
	ciel = mix(ciel, horizon * (0.70 + 0.6 * rideau), bas * 0.92);

	// L'orage s'allume par dedans : les creux et les ourlets laissent passer la lumière, les
	// ventres épais restent sombres devant elle. C'est ce qui donne leur épaisseur aux nuages.
	float mince = 0.12 + 1.1 * creux * creux + 0.7 * ourle * smoothstep(0.30, 0.62, fins);
	for (int i = 0; i < FOYERS; i++) {
		float pres = max(dot(d, foyers[i].xyz), 0.0);
		float serre = pow(pres, 40.0);
		float large = pow(pres, 7.0);
		ciel += foyers[i].w * mince * (lueur * serre + mix(violet, lueur, serre) * large * 0.34);
	}

	if (degage > 0.0) {
		vec2 globe = vec2(atan(d.x, d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
		vec3 nuit = textureLod(etoiles, globe, 0.0).rgb + horizon * exp(-h * 7.0);
		// Il s'ouvre depuis l'œil, en lambeaux.
		float parti = smoothstep(0.0, 0.35, degage * 1.7 - masse * 0.5 - min(r, 3.0) * 0.16);
		ciel = mix(ciel, nuit, parti);
	}
	ALBEDO = ciel * (0.985 + 0.03 * fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453));
}
