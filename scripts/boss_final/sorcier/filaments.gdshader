shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
// Les filaments de chaos : ils s'arrachent de lui, se tordent, montent et se défont. Un seul dessin pour
// tous. Chacun est un ruban face à la caméra ; tout son chemin se calcule ici, sans une ligne de script.
// INSTANCE_CUSTOM : x, son hasard ; y, sa durée ; z, sa longueur ; w, vers où il part (en tours).
// Il se tord surtout de travers à l'écran, à peine vers nous : une courbe qui se tord vers la caméra
// se replie en pointe une fois dessinée à plat, et le ruban y fait un coude.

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

// [param droite] : le travers de l'écran, à son pied ; [param vers_nous] : de son pied vers la caméra.
vec3 chemin(float t, float g, float tour, vec3 droite, vec3 vers_nous) {
	float a = (tour + 0.10 * sin(g * 9.0)) * TAU;
	vec3 dehors = vec3(cos(a), 0.0, sin(a));
	float u = TIME * 0.9 + g * 40.0;
	// Il sort de côté, en douceur, puis la montée l'emporte.
	vec3 p = dehors * (0.30 * t - 0.10 * t * t) + vec3(0.0, 1.0, 0.0) * (0.22 * t + 0.78 * t * t);
	p += droite * chaos * t * (sin(t * 4.2 - u) * 0.62 + sin(t * 8.5 - u * 1.7 + g * 6.0) * 0.20);
	p += droite * chaos * t * (sin(t * 5.1 - u * 1.2 + 2.0) * 0.35 + sin(t * 9.5 - u * 2.1) * 0.10);
	p += vers_nous * chaos * 0.12 * t * sin(t * 3.0 - u * 0.8 + g * 2.0);
	p.y += chaos * 0.25 * t * sin(t * 6.0 - u * 1.3 + g * 3.0);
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
	vec3 vers_nous = CAMERA_POSITION_WORLD - depart;
	vers_nous = normalize(vec3(vers_nous.x, 0.0, vers_nous.z) + vec3(1e-4, 0.0, 0.0));
	vec3 droite = vec3(-vers_nous.z, 0.0, vers_nous.x);
	vec3 ici = depart + chemin(le_long, g, tour, droite, vers_nous) * longueur * taille;
	vec3 la = depart + chemin(le_long + 0.03, g, tour, droite, vers_nous) * longueur * taille;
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
