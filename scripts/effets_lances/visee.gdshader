// La visée d'un objet à lancer (apercu_lancer.gd) : un fil et un trait gravé, clairs sur
// un liseré d'ombre, lisibles sur l'herbe comme sur la neige.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 clair : source_color = vec3(0.93, 0.88, 0.76);
uniform bool fil = false;       // le fil de la course, sinon le trait au sol
uniform float opacite = 0.9;
uniform bool refuse = false;    // ce tir ne partira pas : aussi fort, mais brisé, en braise sombre
uniform vec3 interdit : source_color = vec3(0.76, 0.29, 0.14);
uniform float large = 0.9;      // largeur du voile, à l'intérieur du trait (m)

void vertex() {
	vec3 point = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (fil) {
		// NORMAL : le sens de la course. Jamais moins d'un pixel de large.
		vec3 cote = normalize(cross(mat3(MODELVIEW_MATRIX) * NORMAL, point) + vec3(0.00001));
		point += cote * UV.y * max(0.07, -point.z * 0.010);
	}
	VERTEX = point;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (fil) {
		// UV.x : part du trajet, de la main (0) à l'arrivée (1) ; UV.y : de -1 à 1.
		float loin = abs(UV.y);
		float trait = 1.0 - smoothstep(0.48, 0.64, loin);
		float ombre = (1.0 - smoothstep(0.6, 1.0, loin)) * 0.55;
		float parait = smoothstep(0.0, 0.14, UV.x) * mix(0.8, 1.0, UV.x);
		float coule = 0.86 + 0.14 * smoothstep(0.6, 1.0, sin((UV.x * 3.0 - TIME * 0.9) * TAU));
		ALBEDO = (refuse ? interdit : clair) * trait * coule;
		ALPHA = max(trait, ombre) * parait * opacite;
		if (refuse) {
			ALPHA *= step(fract(UV.x * 10.0), 0.7);
		}
	} else {
		// UV.x : part du tour ; UV.y : mètres depuis le bord exact, vers l'intérieur.
		float pixel = fwidth(UV.y);
		float epais = max(0.05, pixel * 1.7);
		float trait = smoothstep(0.0, pixel, UV.y) * (1.0 - smoothstep(epais, epais + pixel, UV.y));
		float ombre = (1.0 - smoothstep(epais, epais * 3.5, UV.y)) * 0.38;
		// Huit entailles qui tournent lentement, comme sur un cadran.
		float tour = abs(fract((UV.x + TIME * 0.006) * 8.0) - 0.5) / 8.0;
		float entaille = 1.0 - smoothstep(0.0016, 0.0016 + fwidth(UV.x) * 1.5, tour);
		entaille *= 1.0 - smoothstep(large * 0.32, large * 0.36, UV.y);
		float voile = pow(clamp(1.0 - UV.y / large, 0.0, 1.0), 2.0) * 0.20;
		float blanc = max(trait, entaille * 0.8);
		float sombre = ombre * (1.0 - blanc);
		ALBEDO = (refuse ? interdit : clair) * (blanc + voile) / max(blanc + voile + sombre, 0.001);
		ALPHA = clamp(blanc + sombre + voile, 0.0, 1.0) * opacite;
		if (refuse) {
			ALPHA *= step(fract(UV.x * 10.0), 0.7);
		}
	}
}
