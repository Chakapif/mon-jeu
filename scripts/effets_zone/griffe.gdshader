// Les griffes de roche noire qui se referment sur le héros. Leur fil, leur contour ou leurs
// fentes brûlent en or, comme le dit « gestes » : ce coup se pare. Entières quand elles frappent, elles tombent
// ensuite en éclats, la pointe d'abord, et l'or s'éteint.
// UV.x : 0 sur le fil, 1 dans le dos ; UV.y : de la base à la pointe.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 roche : source_color = vec3(0.045, 0.04, 0.06);
uniform vec3 lisere : source_color = vec3(1.0, 0.7, 0.2);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.95, 0.8);
uniform float fil_or = 1.0;     // largeur du fil doré, de 0 à 1
uniform float veines_or = 0.0;  // la lumière est dans les fentes de la roche
uniform float contour_or = 1.0; // elle vient de derrière, et n'accroche que le contour
uniform float brise = 0.0;      // le fil s'interrompt
uniform float force = 0.0;     // elle se charge
uniform float age = -1.0;
uniform float defait_s = 0.4;

varying float tirage;  // chaque griffe a sa pierre

void vertex() {
	tirage = dot(normalize(MODEL_MATRIX[0].xyz), vec3(1.7, 0.0, 0.9));
}

void fragment() {
	vec2 lu = vec2(UV.x * 0.4 + tirage, UV.y * 0.8 + tirage);
	vec4 n = texture(bruit, lu);
	// Elle se ronge en éclats, la pointe d'abord.
	float parti = clamp(age / defait_s, 0.0, 1.0);
	float reste = 1.35 - UV.y * 0.35 - 0.5 * n.r - 1.5 * smoothstep(0.35, 1.0, parti);
	if (age >= 0.0 && reste < 0.0) {
		discard;
	}
	// Le contour suit la forme lisse ; la pierre, elle, est taillée à facettes.
	float face = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	vec3 facette = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(facette, VIEW) < 0.0 ? -facette : facette;
	ALBEDO = roche * (0.6 + 1.3 * n.r);
	ROUGHNESS = 0.35 + 0.4 * n.r;
	SPECULAR = 0.6;
	// Le fil : une braise d'or, presque blanche au cœur, de plus en plus large jusqu'au coup.
	float bord = UV.x + 0.12 * (n.b - 0.5);
	float plein = mix(1.0, smoothstep(0.3, 0.6, texture(bruit, vec2(tirage, UV.y * 1.6)).b), brise);
	float large = (mix(0.05, 0.12, force) + 0.1 * UV.y) * fil_or * plein;
	float fil = (1.0 - smoothstep(large, large + 0.02 + 0.1 * fil_or, bord)) * step(0.001, fil_or) * plein;
	float coeur = (1.0 - smoothstep(0.0, large * 0.8 + 0.001, bord)) * plein;
	float contour = pow(1.0 - face, 3.0) * contour_or;
	float pointe = pow(UV.y, 5.0) * fil_or;
	float creux = 0.3 * smoothstep(0.55, 0.0, bord) * fil_or;
	// La lumière est dans la pierre : des fentes brûlantes, qui gagnent de la base à la pointe.
	float fente = abs(texture(bruit, lu * vec2(1.0, 0.6) + 0.4).r - 0.5);
	float veine = exp(-fente * 45.0);
	float ouverte = smoothstep(UV.y * 0.7, UV.y * 0.7 + 0.25, force) * (0.8 + 0.2 * sin(TIME * 5.0 + UV.y * 9.0 + tirage * 7.0));
	float braise = exp(-fente * 60.0) * ouverte * veines_or;
	float rougeoie = 0.4 * exp(-fente * 13.0) * ouverte * veines_or;
	// D'en bas, la lumière du sol prend le pied des griffes.
	float pied = 0.35 * exp(-UV.y * 5.0) * contour_or * (1.0 - face * 0.6);
	float cassure = age >= 0.0 ? 1.0 - smoothstep(0.0, 0.12, reste) : 0.0;
	float eclaire = 0.55 + 0.45 * force;
	// Jamais plus que « lisere » : au-delà, l'or saturerait en jaune plat.
	float brule = clamp((fil + 0.45 * contour + 0.6 * pointe + creux + pied) * eclaire * (1.0 - parti) + braise + rougeoie, 0.0, 1.0);
	float blanc = clamp(max(max(coeur, 0.7 * pointe) * eclaire, braise), 0.0, 1.0);
	EMISSION = magie * veine * 0.7 * (1.0 - brule) * (1.0 - veines_or) + mix(lisere, lisere_vif, blanc) * brule
			+ magie * cassure * 0.8;
}
