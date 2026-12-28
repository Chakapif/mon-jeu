// Les griffes de roche noire qui se referment sur le héros. Leur fil et leur contour brûlent
// en or : ce coup se pare. Après le coup elles tombent en éclats, de la pointe à la base.
// UV.x : 0 sur le fil, 1 dans le dos ; UV.y : de la base à la pointe.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 roche : source_color = vec3(0.045, 0.04, 0.06);
uniform vec3 lisere : source_color = vec3(1.0, 0.7, 0.2);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.95, 0.8);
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
	float reste = 1.25 - UV.y * 0.55 - 0.5 * n.r - parti * 1.3;
	if (age >= 0.0 && reste < 0.0) {
		discard;
	}
	vec3 normale = dot(NORMAL, VIEW) < 0.0 ? -NORMAL : NORMAL;
	NORMAL = normale;
	float face = clamp(dot(normale, VIEW), 0.0, 1.0);
	ALBEDO = roche * (0.6 + 1.3 * n.r);
	ROUGHNESS = 0.35 + 0.4 * n.r;
	SPECULAR = 0.6;
	// Le fil : une braise d'or, presque blanche au cœur, de plus en plus large jusqu'au coup.
	float bord = UV.x + 0.12 * (n.b - 0.5);
	float large = mix(0.05, 0.12, force) + 0.1 * UV.y;
	float fil = 1.0 - smoothstep(large, large + 0.12, bord);
	float coeur = 1.0 - smoothstep(0.0, large * 0.8, bord);
	float contour = pow(1.0 - face, 3.0);
	float pointe = pow(UV.y, 5.0);
	float veine = exp(-abs(texture(bruit, lu * vec2(1.0, 0.6) + 0.4).r - 0.5) * 45.0);
	float cassure = age >= 0.0 ? 1.0 - smoothstep(0.0, 0.12, reste) : 0.0;
	float eclaire = 0.55 + 0.45 * force;
	// Jamais plus que « lisere » : au-delà, l'or saturerait en jaune plat.
	float brule = clamp((fil + 0.45 * contour + 0.6 * pointe + 0.3 * smoothstep(0.55, 0.0, bord)) * eclaire + cassure, 0.0, 1.0);
	EMISSION = magie * veine * 0.7 * (1.0 - brule) + mix(lisere, lisere_vif, clamp(max(coeur, 0.7 * pointe) * eclaire, 0.0, 1.0)) * brule;
}
