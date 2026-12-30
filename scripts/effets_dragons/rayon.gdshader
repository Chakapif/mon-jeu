// Le cœur d'un feu craché : un seul fuseau plein, de la gueule jusqu'au sol, sans aucun trou.
// Les bouffées de feu.gdshader volent autour. La maille est un tube d'un mètre (rayon.gd) ;
// ici on le tend entre « bouche » et « impact ». Vu de côté ou dans l'axe, son milieu reste
// blanc de chaleur et ses bords s'effilochent : on ne voit jamais un cylindre.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0, 0.36, 0.09);
uniform vec3 coeur : source_color = vec3(1.0, 0.8, 0.42);
uniform vec3 bouche = vec3(0.0);
uniform vec3 impact = vec3(0.0, 0.0, 1.0);
uniform float bouche_m = 0.4;  // rayon à la gueule
uniform float bout_m = 2.0;    // et au sol
uniform float queue = 0.0;     // la part du trajet déjà quittée par le feu, puis celle qu'il a atteinte
uniform float tete = 1.0;
uniform float temps = 0.0;
uniform float vitesse = 60.0;  // m/s
uniform float energie = 1.4;
uniform float blanc = 0.5;     // blancheur du cœur : basse pour un feu teinté, sinon c'est une lame de lumière
uniform float pres_m = 5.0;    // plus près de la caméra que cela, il s'efface

varying vec3 dehors;
varying vec3 axe;
varying vec3 vue;
varying float long_m;
varying float part;
varying float tour;

void vertex() {
	vec3 trajet = impact - bouche;
	float longueur = max(length(trajet), 0.01);
	vec3 droit = trajet / longueur;
	vec3 cote = normalize(cross(droit, abs(droit.y) > 0.98 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	vec3 haut = cross(droit, cote);
	part = mix(queue, tete, VERTEX.z);
	long_m = part * longueur;
	tour = UV.x;
	vec3 rayon = cote * VERTEX.x + haut * VERTEX.y;
	// Il ondule et gonfle par paquets qui filent vers le sol.
	float gonfle = textureLod(bruit, vec2(UV.x, long_m * 0.035 - temps * vitesse * 0.035), 0.0).r;
	float large = mix(bouche_m, bout_m, pow(part, 0.85)) * (0.75 + 0.5 * gonfle);
	vec3 ou = bouche + trajet * part + rayon * large;
	vue = (MODELVIEW_MATRIX * vec4(ou, 1.0)).xyz;
	dehors = mat3(MODELVIEW_MATRIX) * rayon;
	axe = mat3(MODELVIEW_MATRIX) * droit;
	VERTEX = vue;
}

void fragment() {
	// Son épaisseur vue d'ici : 1 au milieu, 0 sur les bords, même quand on regarde dans son axe.
	vec3 a = normalize(axe);
	vec3 vers = normalize(-vue);
	vec3 travers = vers - a * dot(vers, a);
	float plein = clamp(dot(normalize(dehors), travers / max(length(travers), 0.001)), 0.0, 1.0);
	float file = long_m - temps * vitesse;
	vec4 gros = texture(bruit, vec2(tour, file * 0.03));
	vec4 fin = texture(bruit, vec2(tour * 3.0 + gros.g * 0.3, file * 0.075 + 0.4));
	float n = gros.r * 0.55 + fin.b * 0.45;
	float chaud = plein * 1.05 + (n - 0.5) * 0.9 * (1.0 - 0.45 * plein) - 0.12 * part;
	float ici = smoothstep(0.12, 0.5, chaud);
	// Le devant du feu et la fin qui quitte la gueule sont effilochés : on ne voit jamais le tube coupé.
	ici *= 1.0 - smoothstep(tete - 0.22, tete, part + 0.2 * (n - 0.4));
	ici *= queue > 0.0 ? smoothstep(queue, queue + 0.2, part + 0.15 * (n - 0.5)) : 1.0;
	ici *= smoothstep(pres_m * 0.3, pres_m, -vue.z);
	vec3 feu = mix(teinte * 0.55, teinte * 1.2, smoothstep(0.2, 0.55, chaud));
	feu = mix(feu, coeur * 1.15, smoothstep(0.5, 0.85, chaud));
	feu = mix(feu, mix(coeur, vec3(1.0), blanc) * 1.2, smoothstep(0.85, 1.1, chaud));
	ALBEDO = feu * energie * ici;
	ALPHA = ici * mix(0.55, 0.92, smoothstep(0.3, 0.8, chaud));
}
