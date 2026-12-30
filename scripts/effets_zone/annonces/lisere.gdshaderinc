// La seule touche de couleur, au bord exact de la zone. La forme dit la même chose que la
// teinte. Esquiver : une braise sombre, déchirée, qui ronge. Parer : une lumière sacrée, or
// blanc au cœur, qui déborde sur la pierre et bat vers le milieu. Ses flammes et ses rayons
// sont à part (flammes.gdshader, rais.gdshader). Se range après annonce.gdshaderinc.

const int PARER = 1;
const int AUCUN = 2;

uniform int geste = 0;
uniform vec3 lisere : source_color = vec3(0.45, 0.06, 0.01);
uniform vec3 lisere_vif : source_color = vec3(0.75, 0.22, 0.07);
uniform float epais_m = 0.12;    // au plus large
uniform float epais_min_m = 0.012;  // esquiver : et au plus mince, là où la braise s'éteint presque
uniform float dehors_m = 0.0;     // esquiver : jusqu'où la pierre éclate au-dehors ; 0 : un trait au bord exact
uniform float eclaire_m = 0.9;   // parer : jusqu'où il éclaire la pierre, vers le dedans
uniform float brise = 0.0;       // parer : 0, un trait d'un seul tenant ; 1, des éclats de trait
uniform float veines_or = 0.0;   // parer : la lumière est dans les fentes du sol (sol.gdshader)
uniform float fixe = 0.0;  // 1 : la zone ne suit plus le joueur, le bord s'avive

void poser_le_lisere(float dedans, float le_long, float pixel, inout vec3 lumiere, inout float voile) {
	if (geste != AUCUN) {
		float la = smoothstep(0.0, 0.035, part) * tient();
		float bientot = max(smoothstep(0.8, 1.0, part), 0.8 * fixe);
		float d = max(dedans, 0.0);
		if (geste == PARER) {
			// La couleur du boss se tait près du bord : l'or brûle sur du noir.
			float nuit = 0.9 * exp(-d / (eclaire_m * 0.55)) * la * (1.0 - 0.85 * veines_or);
			lumiere *= 1.0 - nuit;
			voile = max(voile, nuit);
			// La pierre éclairée, plus loin à chaque battement qui part vers le milieu.
			float rugueux = textureLod(bruit, vec2(le_long * 0.31, dedans * 0.6), max(log2(pixel * 200.0), 0.0)).r;
			float onde = pow(0.5 + 0.5 * sin(d * 5.0 - TIME * 5.5), 3.0);
			float halo = exp(-d / (eclaire_m * 0.42)) * (0.5 + 0.5 * bientot) + 0.4 * onde * exp(-d / eclaire_m);
			// Jamais au-delà de sa propre couleur : ajouté sans frein, l'or virerait au jaune plat.
			lumiere += lisere * halo * (0.2 + 1.0 * rugueux) * la * (1.0 - clamp(lumiere, 0.0, 1.0)) * (1.0 - 0.6 * veines_or);
			// Le trait : doré, et presque blanc au cœur. Il ondule à peine, comme une flamme droite.
			float large = max(epais_m, pixel * 2.4) * (0.85 + 0.3 * textureLod(bruit, vec2(le_long * 0.2, TIME * 0.25), 1.0).b);
			// Brisé : il s'amincit et pâlit par endroits, sans jamais disparaître.
			float plein = mix(1.0, smoothstep(0.32, 0.6, textureLod(bruit, vec2(le_long * 0.19, 0.4), 0.5).b), brise);
			large = max(large * mix(0.3, 1.15, plein), pixel * 1.3);
			float trait = (1.0 - smoothstep(large * 0.7, large + pixel, dedans)) * mix(0.4, 1.0, plein);
			float coeur = smoothstep(0.62, 0.15, abs(dedans / large - 0.42));
			lumiere = mix(lumiere, mix(lisere, lisere_vif, coeur * (0.75 + 0.25 * sin(TIME * 5.5 + le_long * 0.6))), trait * la);
			voile = mix(voile, 1.0, trait * la);
		} else if (dehors_m > 0.0) {
			// La pierre éclate le long du bord, en plaques de 30 à 90 cm. Chacune cède plus ou moins
			// loin au-dehors, a sa largeur, son biais et son feu ; certaines sont éteintes, et leur
			// cassure noire garde la limite.
			float suite = le_long * 1.7 + 1.6 * textureLod(bruit, vec2(le_long * 0.13, 0.3), 1.0).r;
			float ici = fract(suite);
			vec3 tirage = fract(sin(floor(suite) * vec3(12.9898, 78.233, 37.719)) * 43758.5453);
			float biais = tirage.z < 0.5 ? ici : 1.0 - ici;
			float menu = textureLod(bruit, vec2(le_long * 0.9, 0.62), clamp(log2(pixel * 460.0), 0.0, 5.0)).r;
			float cede = dehors_m * smoothstep(0.0, 0.5, part) * clamp(0.65 * tirage.x + 0.45 * biais * tirage.y + 0.5 * (menu - 0.45), 0.0, 1.0);
			float bord = dedans + cede;
			float large = max(epais_min_m + epais_m * (0.3 + 1.1 * tirage.z * tirage.z) * mix(1.0, biais, 0.6), pixel * 1.4);
			float dessus = smoothstep(-pixel, 0.0, bord);
			float trait = dessus * (1.0 - smoothstep(large * 0.85, large + max(pixel, 0.012), bord));
			float en_feu = step(mix(0.40, 0.12, bientot), tirage.y);
			float grain_fin = textureLod(bruit, vec2(le_long * 0.6, bord * 1.8 + 0.1), clamp(log2(pixel * 400.0), 0.0, 5.0)).r;
			float couve = 0.6 + 0.4 * sin(TIME * (0.8 + 1.4 * tirage.x) + tirage.z * 6.28);
			// La terre brûlée, du bord cassé jusque dans la zone.
			float ombre = dessus * 0.88 * exp(-max(bord - large - cede, 0.0) * 8.0) * la;
			lumiere *= 1.0 - ombre;
			voile = max(voile, ombre);
			// Jamais plus clair que « vif » : une braise trop chaude jaunit, et se lirait « parer ».
			float chaleur = clamp((1.15 - bord / large) * smoothstep(0.2, 0.55, grain_fin) * mix(couve, 1.0, bientot), 0.0, 1.0);
			vec3 braise = mix(lisere * 0.12, mix(lisere, lisere_vif, 0.5 * chaleur + 0.5 * bientot), smoothstep(0.05, 0.6, chaleur));
			lumiere = mix(lumiere, mix(lisere * 0.05, braise, en_feu), trait * la);
			voile = mix(voile, 0.96, trait * la);
		} else {
			float n = textureLod(bruit, vec2(le_long * 0.11, 0.3), 1.0).r;
			float net = textureLod(bruit, vec2(le_long * 0.47, 0.7), 0.0).b;
			float large = max(epais_min_m + (epais_m - epais_min_m) * net * net * smoothstep(0.25, 0.6, n), pixel * 1.1);
			float trait = 1.0 - smoothstep(large, large + max(pixel, 0.015), dedans);
			float vif = smoothstep(0.35, 0.7, textureLod(bruit, vec2(le_long * 0.23, TIME * 0.06), 0.5).r);
			// Une ombre serrée le détache d'un sol clair, et de la lumière du boss.
			float ombre = 0.75 * exp(-d * 11.0) * la;
			lumiere *= 1.0 - ombre;
			voile = max(voile, ombre);
			// Jamais plus clair que « vif » : une braise trop chaude jaunit, et se lirait « parer ».
			lumiere = mix(lumiere, mix(lisere, lisere_vif, clamp(0.75 * vif + 0.5 * bientot, 0.0, 1.0)), trait * la);
			voile = mix(voile, 0.96, trait * la);
		}
	}
}
