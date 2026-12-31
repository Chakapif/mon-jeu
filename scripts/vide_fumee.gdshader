shader_type spatial;
// vide_fumee.gdshader — La fumée des sorts du Tisseombre (effets_vide.gd).
// Une image toujours face à la caméra, comme particule_douce.gdshader, mais mêlée et non
// ajoutée : son cœur est noir, il se lit de jour. En vieillissant, elle se ronge par le bord
// (un bruit), et ce bord rongé prend un liseré violet : c'est lui qu'on voit de nuit.
// Les images de assets/effets/particules ont un fond noir : leur clarté sert de transparence.
// Une planche d'images animées (Unity Labs, assets/effets/unity_labs) se lit une fois dans la
// vie du grain, deux images fondues : « cases » donne sa grille, sa transparence sert de matière.
// Une seule matière par image : tous les ennemis maudits la partagent.
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

uniform sampler2D image : filter_linear_mipmap, repeat_disable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec4 lisere : source_color = vec4(0.45, 0.2, 0.58, 1.0);
uniform float force_lisere = 0.9;   // 0 : rien que du noir
uniform float ronge = 0.55;         // la part mangée au bout de sa vie
uniform float largeur_lisere = 0.18;
uniform float densite = 1.4;        // plus de 1 : un cœur plein, opaque
uniform vec2 cases = vec2(1.0);     // la grille de la planche ; (1, 1) : une seule image
uniform float transparence = 0.0;   // 1 : la planche a sa transparence, 0 : sa clarté en tient lieu
// Le relief de la planche (sa lumière d'origine) : ses volutes s'éclaircissent vers cette teinte.
uniform vec4 relief : source_color = vec4(0.25, 0.17, 0.28, 1.0);
uniform float force_relief = 0.0;

varying float age;
varying float graine;

void vertex() {
	float angle = INSTANCE_CUSTOM.x;
	age = INSTANCE_CUSTOM.y;
	graine = fract(angle * 0.1591);
	float taille = length(MODEL_MATRIX[0].xyz);
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	VERTEX = vec3(VERTEX.x * cos(angle) - VERTEX.y * sin(angle),
			VERTEX.x * sin(angle) + VERTEX.y * cos(angle), 0.0) * taille;
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
}

vec4 case_de(float n, vec2 uv) {
	n = min(floor(n), cases.x * cases.y - 1.0);
	return texture(image, (uv + vec2(mod(n, cases.x), floor(n / cases.x))) / cases);
}

void fragment() {
	float vue = age * (cases.x * cases.y - 1.0);
	vec4 t = mix(case_de(vue, UV), case_de(vue + 1.0, UV), fract(vue));
	float a = mix(t.r, t.a, transparence);
	float n = texture(bruit, UV * 0.7 + vec2(graine * 3.7, graine * 1.9 + age * 0.15)).r;
	float matiere = a * (0.55 + 0.9 * n);
	float seuil = 0.04 + age * ronge;
	float plein = smoothstep(seuil, seuil + 0.12, matiere);
	float bord = plein * (1.0 - smoothstep(seuil + 0.02, seuil + 0.02 + largeur_lisere, matiere));
	float clarte = max(t.r, max(t.g, t.b));
	vec3 corps = mix(COLOR.rgb, relief.rgb, clamp(clarte * force_relief, 0.0, 1.0));
	ALBEDO = mix(corps, lisere.rgb, clamp(bord * force_lisere, 0.0, 1.0));
	ALPHA = clamp(plein * min(a * densite, 1.0) * COLOR.a + bord * force_lisere * 0.5 * COLOR.a, 0.0, 1.0);
}
