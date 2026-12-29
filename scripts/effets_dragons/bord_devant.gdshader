// Le bord d'une attaque, redessiné par-dessus les flammes : on le voit même à travers un feu
// qui brûle déjà. Le relief et les mottes le cachent toujours. Voir terre.gdshader.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "terre.gdshaderinc"
#include "res://scripts/effets_zone/annonces/lisere.gdshaderinc"
#include "bord.gdshaderinc"

uniform float devant = 0.75;  // ce qu'il en reste par-dessus le feu

varying vec2 place;

void vertex() {
	place = VERTEX.xz;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.987;
}

void fragment() {
	float dedans = relever(place).g;
	if (abs(dedans) > 1.6) {
		discard;
	}
	float pixel = max(length(dFdx(place)), length(dFdy(place)));
	// Le même réseau de fissures que terre.gdshader : les deux dessins se recouvrent.
	vec4 gros = texture(bruit, place * 0.11);
	vec4 moyen = texture(bruit, place * 0.37 + 0.3);
	vec4 fin = texture(bruit, place * 1.1);
	vec4 maille = texture(bruit, place * 0.052 + 0.045 * vec2(gros.r, moyen.r) + 0.012 * fin.rb);
	float cote = maille.g * 0.85 + (moyen.b - 0.45) * 0.22;
	float le_long = atan(place.y - origine.y, place.x - origine.x) * 7.0 + length(place - origine) * 0.8;
	vec3 lueur = vec3(0.0);
	float voile = 0.0;
	poser_le_bord(bord_brise(dedans, maille, moyen.b), le_long, cote, place, pixel, lueur, voile);
	ALBEDO = lueur;
	ALPHA = clamp(voile * devant, 0.0, 1.0);
}
