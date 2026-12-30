shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Ce qui flotte dans l'air ou dans l'eau : cendres, braises, neige marine, givre. Les
// grains vivent dans une boîte qui suit la caméra : quand l'un en sort, il rentre par
// l'autre côté. Tout se calcule ici, sans rien coûter au processeur (poussiere.gd).

uniform vec4 couleur : source_color = vec4(1.0);
uniform float eclat = 1.0;
uniform float boite_m = 28.0;
uniform float taille_m = 0.05;
uniform vec3 vent = vec3(0.1, -0.5, 0.05);  // mètres par seconde
uniform float remous_m = 0.5;
// Les grains ne naissent pas plus bas que ça, dans le monde (la lave, un sol).
uniform float plancher = -100000.0;
uniform float presence : hint_range(0.0, 1.0) = 1.0;

varying float vu;

void vertex() {
	// INSTANCE_CUSTOM : place dans la boîte (0 à 1), puis hasard.
	float h = INSTANCE_CUSTOM.w;
	vec3 la = INSTANCE_CUSTOM.xyz * boite_m + vent * TIME * mix(0.6, 1.5, h);
	la += remous_m * vec3(sin(TIME * 0.9 + h * 40.0), sin(TIME * 0.6 + h * 71.0) * 0.4, cos(TIME * 0.7 + h * 53.0));
	vec3 camera = INV_VIEW_MATRIX[3].xyz;
	vec3 centre = mod(la - camera, boite_m) - boite_m * 0.5;
	float loin = length(centre) / (boite_m * 0.5);
	vu = smoothstep(1.0, 0.75, loin) * smoothstep(0.03, 0.12, loin) * step(plancher, camera.y + centre.y);
	float tour = TIME * mix(-2.0, 2.0, fract(h * 17.0)) + h * 30.0;
	vec2 coin = mat2(vec2(cos(tour), sin(tour)), vec2(-sin(tour), cos(tour))) * VERTEX.xy * vec2(1.0, mix(0.4, 1.0, fract(h * 7.0)));
	vec3 ici = camera + centre + (INV_VIEW_MATRIX[0].xyz * coin.x + INV_VIEW_MATRIX[1].xyz * coin.y) * taille_m * mix(0.5, 1.7, fract(h * 29.0));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ici, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(ici, 1.0)).xyz;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = couleur.rgb * eclat;
	ALPHA = couleur.a * vu * presence * smoothstep(1.0, 0.35, d);
}
