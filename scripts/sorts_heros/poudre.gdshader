// Des grains très fins dans l'air : pollen du soin, poudre de glace, braises. Tous en un
// seul dessin. Une instance par grain, comme dans effets_lances/bouffees.gdshader :
//   place : son départ ; échelle x : taille (m) ; y : durée (s) ; z : 1 + tirage
//   INSTANCE_CUSTOM : trajet jusqu'à l'arrêt (m), puis retard (s) ; COLOR : teinte.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float age = 0.0;
uniform float arrive_s = 0.6;
uniform float monte = 0.2;      // m/s
uniform float tourne = 0.0;     // rad/s autour du centre de l'effet
uniform float flotte = 0.12;    // mètres : elle hésite dans l'air
uniform float opacite = 0.0;    // 0 : de la lumière, 1 : de la matière
uniform float energie = 1.6;
uniform float etire = 0.0;      // allongée par sa vitesse
uniform float boucle = 0.0;     // en secondes : chaque grain repart après ce temps ; 0 : une seule fois

varying float force;

// [depart] et [trajet] : autour du centre de l'effet.
vec3 ou_est(vec3 depart, vec3 trajet, float t, float tirage, float va) {
	vec3 ici = depart + trajet * va;
	float a = tourne * t;
	ici = vec3(ici.x * cos(a) - ici.z * sin(a), ici.y + monte * t, ici.x * sin(a) + ici.z * cos(a));
	return ici + flotte * min(t * 2.0, 1.0) * vec3(sin(t * 2.1 + tirage * 40.0), 0.6 * sin(t * 1.7 + tirage * 70.0), cos(t * 1.9 + tirage * 55.0));
}

void vertex() {
	float taille = length(MODEL_MATRIX[0].xyz);
	float duree = length(MODEL_MATRIX[1].xyz);
	float tirage = length(MODEL_MATRIX[2].xyz) - 1.0;
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	t = boucle > 0.0 ? mod(t, boucle) : t;
	float k = clamp(t / duree, 0.0, 1.0);
	vec3 depart = MODEL_MATRIX[3].xyz - NODE_POSITION_WORLD;
	vec3 ici = ou_est(depart, INSTANCE_CUSTOM.xyz, t, tirage, 1.0 - exp(-3.0 * t / arrive_s));
	vec3 avant = ou_est(depart, INSTANCE_CUSTOM.xyz, t - 0.02, tirage, 1.0 - exp(-3.0 * max(t - 0.02, 0.0) / arrive_s));
	vec3 vue = (VIEW_MATRIX * vec4(ici + NODE_POSITION_WORLD, 1.0)).xyz;
	vec2 file = (VIEW_MATRIX * vec4(ici - avant, 0.0)).xy * 50.0;
	float vif = length(file);
	vec2 axe = vif > 0.01 ? file / vif : vec2(0.0, 1.0);
	vec2 coin = VERTEX.xy * vec2(1.0, 1.0 + etire * vif) * taille;
	vue.xy += vec2(-axe.y, axe.x) * coin.x + axe * coin.y;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = vue;
	force = step(0.0001, t) * smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.55, 1.0, k));
	force *= 0.65 + 0.35 * sin(t * 9.0 + tirage * 90.0);
	force *= smoothstep(0.6, 1.8, -vue.z);
}

void fragment() {
	float d = max(1.0 - length(UV * 2.0 - 1.0), 0.0);
	float a = d * d * (0.6 + 0.8 * d) * force * COLOR.a;
	ALBEDO = COLOR.rgb * energie * a;
	ALPHA = a * opacite;
}
