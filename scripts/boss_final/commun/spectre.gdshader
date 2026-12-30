// Le fantôme d'une bête : son vrai corps en fumée. Le bord s'allume, le milieu se devine, et des
// lambeaux y montent. Sa couleur reste celle qu'on lui donne, pour le lire d'un coup d'œil.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled;

uniform sampler2D image : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0, 0.35, 0.29);
uniform float dense = 1.0;  // plus haut : on le voit mieux, sur un fond clair
uniform float seuil = 0.0;  // au-dessous, l'image est un trou (le bord des plumes)
varying vec3 ici;

void vertex() {
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 peau = texture(image, UV);
	if (peau.a < seuil) {
		discard;
	}
	float clair = dot(peau.rgb, vec3(0.3, 0.6, 0.1));
	float bord = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.8);
	float fumee = 0.6 * texture(bruit, ici.xy * 0.16 + vec2(ici.z * 0.11, TIME * -0.12)).r
		+ 0.4 * texture(bruit, ici.zy * 0.41 + vec2(0.0, TIME * -0.21)).r;
	float lambeau = smoothstep(0.32, 0.62, fumee);
	float vif = clamp(bord * 0.9 + clair * 0.5, 0.0, 1.0);
	ALBEDO = mix(couleur * 0.16 * dense * dense, mix(couleur, vec3(1.0), bord * bord * 0.35), vif);
	ALPHA = clamp((0.38 + 0.5 * vif) * mix(0.55, 1.0, lambeau) * dense, 0.0, 0.92);
}
