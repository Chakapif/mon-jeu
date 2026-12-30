shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
// Les filaments de chaos : ils s'arrachent de lui, se tordent, montent et se défont. Un seul dessin pour
// tous. Chacun est un ruban face à la caméra ; tout son chemin se calcule ici, sans une ligne de script.
// INSTANCE_CUSTOM : x, son hasard ; y, sa durée ; z, sa longueur ; w, vers où il part (en tours).

uniform vec3 vif : source_color = vec3(0.70, 0.42, 1.0);
uniform vec3 noir : source_color = vec3(0.010, 0.005, 0.022);
uniform float large = 0.05;     // mètres, à sa taille de départ
uniform float violet = 1.0;
uniform float chaos = 0.30;     // mètres : de combien il se tord

varying float le_long;
varying float vie;
varying float hasard;

float h(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

vec3 chemin(float t, float g, float tour) {
	float a = (tour + 0.10 * sin(g * 9.0)) * TAU;
	vec3 dehors = vec3(cos(a), 0.0, sin(a));
	vec3 travers = vec3(-dehors.z, 0.0, dehors.x);
	float u = TIME * 0.9 + g * 40.0;
	// Il sort de côté, puis la montée l'emporte.
	vec3 p = dehors * (0.34 * t - 0.12 * t * t) + vec3(0.0, 1.0, 0.0) * (0.12 * t + 0.88 * t * t);
	p += travers * chaos * t * (sin(t * 5.0 - u) * 0.6 + sin(t * 11.0 - u * 1.7 + g * 6.0) * 0.32);
	p += dehors * chaos * t * (sin(t * 6.3 - u * 1.2 + 2.0) * 0.5 + sin(t * 13.0 - u * 2.1) * 0.22);
	p.y += chaos * 0.35 * t * sin(t * 8.0 - u * 1.3 + g * 3.0);
	return p;
}

void vertex() {
	float tours = TIME / INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x;
	float cycle = floor(tours);
	hasard = h(cycle + INSTANCE_CUSTOM.x * 91.0);
	vie = fract(tours);
	le_long = UV.y;
	float g = hasard * 7.0 + INSTANCE_CUSTOM.x;
	float tour = INSTANCE_CUSTOM.w + (hasard - 0.5) * 0.35;
	float longueur = INSTANCE_CUSTOM.z * (0.6 + 0.8 * hasard);
	float taille = length(MODEL_MATRIX[0].xyz);
	vec3 depart = MODEL_MATRIX[3].xyz;
	vec3 ici = depart + chemin(le_long, g, tour) * longueur * taille;
	vec3 la = depart + chemin(le_long + 0.03, g, tour) * longueur * taille;
	vec3 cote = normalize(cross(la - ici, CAMERA_POSITION_WORLD - ici) + vec3(1e-5));
	float epais = large * taille * (0.35 + 0.65 * sin(PI * clamp(le_long * 0.9 + 0.08, 0.0, 1.0))) * (0.6 + 0.8 * h(g));
	VERTEX = ici + cote * (UV.x - 0.5) * epais;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	// Il pousse depuis le corps, puis se détache par le pied et finit en haut.
	float tete = vie * 1.7;
	float vu = smoothstep(tete, tete - 0.35, le_long) * smoothstep(tete - 1.0, tete - 0.45, le_long);
	vu *= smoothstep(1.0, 0.72, le_long) * smoothstep(1.0, 0.8, vie);
	float grain = 0.55 + 0.45 * sin(le_long * 37.0 - TIME * 5.0 + hasard * 30.0) * sin(le_long * 17.0 + TIME * 2.3);
	float corps = smoothstep(1.0, 0.25, x);
	float coeur = smoothstep(0.38, 0.0, x) * mix(1.0, grain, 0.75);
	float bord = corps * (1.0 - smoothstep(0.35, 0.0, x));
	ALBEDO = (noir * corps + vif * violet * (coeur * 0.95 + bord * 0.10)) * vu;
	ALPHA = clamp(corps * 0.75 * vu, 0.0, 1.0);
}
