shader_type spatial;
// Là où la cascade touche le lac : de l'eau battue à la surface, et des bouffées d'embruns qui en
// montent. UV2.x : hauteur du bord de l'île (rien tant que l'île est sous l'eau) ; UV2.y : 0 pour
// l'écume, sinon la taille d'une bouffée (m), dont les quatre coins sont au même point.
// Points d'une bouffée : r son départ, g sa montée (de 0 à 10 m), b le côté où elle s'en va.
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform sampler2D filets : filter_linear_mipmap, repeat_enable;
uniform float niveau = -0.6;
uniform vec3 blanche = vec3(0.55, 0.6, 0.62);
uniform float lueur = 0.0;
uniform float embruns = 0.4;   // force des bouffées
varying float sortie;
varying float force;           // d'une bouffée ; -1 pour l'écume
varying float hasard;
void vertex() {
	sortie = MODEL_MATRIX[3].y + UV2.x - niveau;
	VERTEX.y += niveau + 0.15 - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	force = -1.0;
	if (UV2.y > 0.0) {
		float age = fract(TIME * 0.21 + COLOR.r);
		float cote = COLOR.b * 6.283;
		VERTEX += vec3(cos(cote), 0.0, sin(cote)) * UV2.y * (0.15 + 0.5 * age);
		VERTEX.y += COLOR.g * 10.0 * (1.0 - (1.0 - age) * (1.0 - age));
		float loin = distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
		float tour = COLOR.r * 40.0 + age * (COLOR.b - 0.5) * 2.0;
		vec2 coin = mat2(vec2(cos(tour), sin(tour)), vec2(-sin(tour), cos(tour))) * (UV - 0.5) * UV2.y * (0.6 + 0.9 * age);
		VERTEX += INV_VIEW_MATRIX[0].xyz * coin.x + INV_VIEW_MATRIX[1].xyz * coin.y;
		force = smoothstep(0.0, 0.18, age) * (1.0 - age) * smoothstep(2.0, 8.0, loin);
		hasard = COLOR.r * 7.0 + COLOR.b * 3.0;
	}
}
void fragment() {
	if (sortie < 0.0) { discard; }
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0;
	ALBEDO = blanche;
	EMISSION = ALBEDO * lueur;
	if (force >= 0.0) {
		float nuage = texture(filets, UV * 0.45 + vec2(hasard, hasard * 1.7 - TIME * 0.02)).b;
		ALPHA = smoothstep(1.0, 0.1, r) * smoothstep(0.25, 0.85, nuage + (1.0 - r) * 0.25) * force * embruns;
	} else {
		float angle = atan(p.y, p.x) / 6.283;
		// L'écume bout au pied de la chute, part vers le large en lambeaux, et se défait.
		float a = textureLod(filets, vec2(angle * 2.0 + 0.1 * sin(r * 5.0), r * 0.55 - TIME * 0.13), 1.0).b;
		float b = texture(filets, UV * 1.7 + vec2(TIME * 0.05, -TIME * 0.03)).b;
		float c = texture(filets, UV * 4.1 - vec2(TIME * 0.07, TIME * 0.05)).b;
		float bruit = a * 0.45 + b * 0.35 + c * 0.35;
		float coeur = 1.0 - smoothstep(0.0, 0.55, r);
		ALPHA = (smoothstep(0.45, 0.95, bruit + coeur * 0.45) * 0.9 + coeur * 0.25) * smoothstep(1.0, 0.35, r + (a - 0.5) * 0.5);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
