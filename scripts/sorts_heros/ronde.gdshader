// Ce que le tourbillon arrache au sol : brins et cailloux tournent autour de lui, puis
// filent droit devant eux quand il s'arrête. Un seul dessin.
//   échelle : la taille (m) ; INSTANCE_CUSTOM : rayon (m), hauteur (m), angle, retard (s)
//   COLOR : r, g : tirages ; b : terre ou herbe (0), ou pierre (1)
shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D terre : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D pierre : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 teinte_terre : source_color = vec3(1.0);
uniform float age = 0.0;
uniform float vitesse = 7.5;     // rad/s
uniform float fin_a = 1000.0;    // l'instant où il s'arrête
uniform float part_s = 0.7;      // le temps qu'ils mettent à retomber

varying float nuance;
varying float genre;

mat3 tourner(vec3 axe, float a) {
	float c = cos(a);
	float s = sin(a);
	float o = 1.0 - c;
	return mat3(
		vec3(o * axe.x * axe.x + c, o * axe.x * axe.y + axe.z * s, o * axe.x * axe.z - axe.y * s),
		vec3(o * axe.x * axe.y - axe.z * s, o * axe.y * axe.y + c, o * axe.y * axe.z + axe.x * s),
		vec3(o * axe.x * axe.z + axe.y * s, o * axe.y * axe.z - axe.x * s, o * axe.z * axe.z + c));
}

void vertex() {
	float taille = length(MODEL_MATRIX[0].xyz);
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	float tourne = min(t, max(fin_a - INSTANCE_CUSTOM.w, 0.0));
	float libre = max(age - fin_a, 0.0);
	float lance = smoothstep(0.0, 0.35, t);
	float w = vitesse * mix(0.75, 1.15, COLOR.r);
	float a = INSTANCE_CUSTOM.z + w * tourne;
	float r = INSTANCE_CUSTOM.x * mix(0.35, 1.0, lance) * (1.0 + 0.05 * sin(t * 6.0 + COLOR.g * 30.0));
	float y = INSTANCE_CUSTOM.y * lance * (0.65 + 0.35 * sin(t * mix(3.0, 6.0, COLOR.g) + COLOR.r * 40.0));
	vec3 ou = vec3(cos(a) * r, y, sin(a) * r);
	ou += vec3(-sin(a), 0.0, cos(a)) * r * w * 0.45 * libre * (1.0 - 0.45 * libre / part_s);
	ou.y = max(ou.y + 1.2 * libre - 7.0 * libre * libre, 0.03);
	float vu = step(0.0001, t) * lance * (1.0 - smoothstep(part_s * 0.7, part_s, libre));
	vec3 axe = normalize(vec3(COLOR.r - 0.5, COLOR.g - 0.4, fract(COLOR.r * 7.1) - 0.5) + vec3(0.001));
	mat3 pose = tourner(axe, COLOR.g * TAU + t * mix(5.0, 17.0, COLOR.r));
	NORMAL = normalize(pose * NORMAL);
	VERTEX = pose * VERTEX * vu + ou / taille;
	genre = COLOR.b;
	nuance = mix(0.7, 1.2, fract(COLOR.g * 5.3));
}

void fragment() {
	vec3 sol = texture(terre, UV * 0.4 + nuance).rgb * teinte_terre;
	ALBEDO = mix(sol, texture(pierre, UV * 0.3 + nuance).rgb, genre) * nuance;
	ROUGHNESS = 1.0;
	BACKLIGHT = ALBEDO * 0.25 * (1.0 - genre);
}
