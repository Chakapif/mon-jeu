shader_type spatial;
// Une ombre qui passe (quête 8) : un mort pâle, sans couleur, qu'on voit au travers ; son
// bord est plus clair, ses pieds se perdent en fumée. La couleur de ses points (foule) ou son
// image (la sœur) dessine ses plis. La couleur de chaque ombre (MultiMesh) règle sa présence :
// alpha 0, elle n'est plus là. Toujours après ombre_fond.gdshader.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D image : source_color, hint_default_white;
uniform vec4 teinte : source_color = vec4(0.62, 0.70, 0.86, 1.0);
uniform vec4 bord : source_color = vec4(0.80, 0.88, 1.0, 1.0);
uniform float corps = 0.72;      // ce qu'elle cache du décor
uniform float eclat = 0.0;       // ce qu'elle luit d'elle-même (la sœur)
uniform float finesse = 2.4;
uniform vec2 efface = vec2(1.0, 3.0);  // m de la caméra : effacée, entière
uniform float presence = 1.0;

varying float la;
varying float haut;

void vertex() {
	la = COLOR.a * presence;
	haut = VERTEX.y;
}

void fragment() {
	vec4 peau = texture(image, UV);
	if (la < 0.02 || peau.a < 0.4) {
		discard;
	}
	float clair = sqrt(dot(peau.rgb * COLOR.rgb, vec3(0.3, 0.55, 0.15)));
	vec3 dehors = FRONT_FACING ? NORMAL : -NORMAL;
	float du_ciel = 0.5 + 0.5 * (INV_VIEW_MATRIX * vec4(dehors, 0.0)).y;
	float f = pow(1.0 - clamp(dot(dehors, VIEW), 0.0, 1.0), finesse);
	ALBEDO = teinte.rgb * (0.05 + 0.85 * clair) * mix(0.35, 1.0, du_ciel) * (1.0 + eclat)
			+ bord.rgb * (f * (0.35 + eclat * 0.5) + eclat * 0.10);
	float fumee = smoothstep(0.0, 0.5, haut);
	float pres = smoothstep(efface.x, efface.y, -VERTEX.z);  // contre la caméra, elle s'efface
	ALPHA = mix(corps, 1.0, f * 0.5) * la * mix(0.12, 1.0, fumee) * pres;
}
