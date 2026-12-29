// Parer : des rayons de lumière montent du bord de la zone, très doux, comme sous un vitrail.
// Des carrés debout sur le contour (sol_brise.gd, rideaux()). UV.y : hauteur, de 0 à 1 ;
// UV2.x : place le long du contour. Presque rien entre le regard et le héros.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "annonce.gdshaderinc"

uniform vec3 lisere : source_color = vec3(0.95, 0.85, 0.65);
uniform float rais_m = 3.0;
uniform float clair = 0.0;         // le sol : 0 sombre, 1 clair comme du sable
uniform float rais_couvre = 0.85;  // 0 : de la lumière pure, perdue sur un sol clair

varying vec2 lu;     // le long du bord, et hauteur de 0 à 1
varying vec2 place;
varying float devant;
varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX.xz;
	lu = vec2(UV2.x, UV.y);
	vec2 regard = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xz - origine;
	devant = smoothstep(-0.3, 0.7, dot(normalize(place - origine + vec2(0.0001)), normalize(regard + vec2(0.0001))));
	VERTEX.y += sol_a(place) + UV.y * rais_m;
}

void fragment() {
	if (avant_la_limite(monde) < 0.0) {
		discard;
	}
	float dedans;
	float le_long;
	mesurer_ou(place, vec2(0.0, lu.x), dedans, le_long);
	float large = textureLod(bruit, vec2(lu.x * 0.10 + TIME * 0.012, 0.21), 1.0).r;
	float fin = textureLod(bruit, vec2(lu.x * 0.31 - TIME * 0.02, 0.63), 0.5).b;
	float rai = smoothstep(0.35, 0.75, large) * (0.35 + 0.9 * smoothstep(0.3, 0.75, fin));
	// Chacun a sa hauteur, et se perd en montant.
	float haut = mix(0.45, 1.0, large) * (0.4 + 0.6 * part);
	float monte = pow(clamp(1.0 - lu.y / haut, 0.0, 1.0), 1.7);
	float vif = rai * monte * smoothstep(0.0, 0.12, part) * tient() * mix(1.0, 0.35, devant) * step(dedans, 0.06);
	vif = min(vif, 1.0) * smoothstep(3.5, 7.0, length(VERTEX));  // tout près de la caméra, ils voileraient l'image
	vif = mix(vif, 1.0 - (1.0 - vif) * (1.0 - vif), clair);  // plus dense, là où la lumière ne suffit pas
	// En plein jour, un rayon se voit à son cœur presque blanc, bordé d'or sombre : pas à un voile.
	float fil = smoothstep(0.25, 0.8, vif * (0.55 + 0.9 * fin));
	ALBEDO = mix(lisere, mix(lisere, vec3(1.0, 0.90, 0.68), fil), clair) * vif;
	ALPHA = clamp(vif * mix(rais_couvre, 0.62, clair), 0.0, 1.0);
}
