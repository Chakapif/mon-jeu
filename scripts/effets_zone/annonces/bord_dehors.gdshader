// Le sol éclaté juste au-dehors d'une zone à esquiver. La limite qu'on voit passe au bord exact
// ou un peu plus loin, jamais en dedans : qui se croit à l'abri l'est. Le maillage est une
// couronne (sol_brise.gd, couronne()) ; UV2 : mètres jusqu'au bord, négatifs, et place le long.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"
#include "lisere.gdshaderinc"

varying vec2 place;
varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX.xz;
	VERTEX.y += sol_a(place);
}

void fragment() {
	if (avant_la_limite(monde) < 0.0) {
		discard;
	}
	float pixel = max(length(dFdx(place)), length(dFdy(place)));
	vec3 lumiere = vec3(0.0);
	float voile = 0.0;
	poser_le_lisere(UV2.x, UV2.y, pixel, lumiere, voile);
	ALBEDO = lumiere;
	ALPHA = voile;
}
