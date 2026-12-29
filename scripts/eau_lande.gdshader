shader_type spatial;
// Eau de la lande : lacs et rivières lentes, une seule matière. Des rides de vent, pas de houle :
// la surface reste plate, à la hauteur du maillage. Fonce avec la profondeur, s'efface sur la berge.
//
// La profondeur et le courant viennent, au choix :
// - des hauteurs du sol (« hauteurs », « zone_relief »), courant nul : le lac de la carte d'essai ;
// - de la couleur des sommets (« par_couleur ») : rouge et vert = direction du courant
//   (0,5 = immobile), bleu = profondeur, de 0 à « profondeur_max » mètres.
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;
uniform sampler2D rides : filter_linear_mipmap, repeat_enable; // r, g pente ; b hauteur (outils/nature/rides.py)
uniform sampler2D hauteurs : filter_linear, repeat_disable;
uniform vec4 zone_relief = vec4(-251.25, -251.25, 502.5, 502.5);
uniform bool par_couleur = false;
uniform float profondeur_max = 4.0;
uniform vec4 eau_claire = vec4(0.055, 0.075, 0.07, 1.0);    // au bord
uniform vec4 eau_profonde = vec4(0.008, 0.017, 0.022, 0.97); // au large ; le dernier nombre : opacité
uniform float trouble = 1.5;         // plus c'est grand, plus vite le fond disparaît
uniform vec3 reflet_bas = vec3(0.16, 0.13, 0.22);  // le ciel à l'horizon
uniform vec3 reflet_haut = vec3(0.045, 0.04, 0.09); // le ciel au-dessus
// Part du ciel de Godot que l'eau reflète en plus. 0 : rien, elle a déjà le sien (« reflet_bas », « reflet_haut »).
uniform float part_du_ciel = 0.0;
uniform vec3 vent = vec3(0.30, 0.18, 1.0); // sens et vitesse (m/s), puis force des rides
uniform float vitesse_courant = 0.9; // m/s, là où le courant est à 1
varying vec3 monde;
varying vec3 donnees; // courant x, z ; profondeur
void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	donnees = par_couleur ? vec3((COLOR.rg - 0.5) * 2.0, COLOR.b * profondeur_max) : vec3(0.0);
}
void fragment() {
	vec2 p = monde.xz;
	float profondeur = par_couleur ? donnees.z
			: max(monde.y - textureLod(hauteurs, (p - zone_relief.xy) / zone_relief.zw, 0.0).r, 0.0);
	vec2 courant = donnees.xy * vitesse_courant;
	// Le courant change de sens d'un endroit à l'autre : deux départs décalés, fondus l'un dans
	// l'autre, sinon l'image s'étirerait sans fin.
	float t = TIME * 0.4;
	float a = fract(t), b = fract(t + 0.5);
	vec2 derive = vent.xy * TIME;
	vec2 fines = mix(texture(rides, (p - derive - courant * a / 0.4) / 2.7).rg,
			texture(rides, (p - derive - courant * b / 0.4) / 2.7 + 0.37).rg, abs(a * 2.0 - 1.0));
	vec2 larges = texture(rides, (p - derive * 1.7) / 9.5).rg;
	// Les risées : le vent n'accroche pas partout.
	float risee = texture(rides, (p - derive * 2.4) / 85.0).b;
	float loin = length(VERTEX);
	float force = vent.z * mix(0.30, 1.15, smoothstep(0.36, 0.66, risee)) * smoothstep(0.0, 0.5, profondeur)
			/ (1.0 + loin * 0.022);
	vec2 pente = ((fines - 0.5) * 0.75 + (larges - 0.5) * 0.55) * force;
	pente += courant * (fines.x - 0.5) * 0.25;
	vec3 n = normalize(vec3(-pente.x, 1.0, -pente.y));
	vec3 vers_l_oeil = normalize(CAMERA_POSITION_WORLD - monde);
	float face = FRONT_FACING ? 1.0 : -1.0;
	// Le ciel dans l'eau : presque rien vu d'en haut, beaucoup en rasant.
	float rase = 1.0 - clamp(dot(n * face, vers_l_oeil), 0.0, 1.0);
	float miroir = 0.04 + 0.80 * rase * rase * rase;
	vec3 r = reflect(-vers_l_oeil, n);
	vec3 ciel = mix(reflet_bas, reflet_haut, smoothstep(0.02, 0.55, abs(r.y)));
	// Le bord monte et descend de quelques centimètres sur la berge.
	float clapot = 0.030 * sin(TIME * 0.9 + p.x * 0.31 + p.y * 0.23) + 0.05 * (larges.x - 0.5);
	float bord = smoothstep(0.02, 0.12, profondeur + clapot);
	float masse = 1.0 - exp(-profondeur * trouble);
	ALBEDO = mix(eau_claire.rgb, eau_profonde.rgb, masse);
	EMISSION = ciel * miroir;
	RADIANCE = vec4(vec3(0.0), 1.0 - part_du_ciel);
	ALPHA = clamp(max(masse * eau_profonde.a, miroir) + 0.10, 0.0, 1.0) * bord;
	NORMAL = normalize((VIEW_MATRIX * vec4(n * face, 0.0)).xyz);
	ROUGHNESS = mix(0.16, 0.42, clamp(loin / 90.0, 0.0, 1.0)); // au loin, l'éclat s'étale au lieu de scintiller
	SPECULAR = 0.35;
}
