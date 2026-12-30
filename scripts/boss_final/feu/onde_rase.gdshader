shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// Des ronds de braise qui courent au ras du sol, de l'oiseau vers le bord : voilà d'où vient la
// vague basse, et à quelle allure. Ils ne blessent pas. Piloté par attaques_feu.gd.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 braise : source_color = vec3(0.85, 0.34, 0.11);
uniform vec3 vif : source_color = vec3(1.0, 0.54, 0.24);
uniform float pas_m = 5.0;       // d'un rond au suivant
uniform float rayon_max = 42.0;  // au-delà, plus rien
uniform float course_m = 0.0;    // ce qu'ils ont déjà parcouru
uniform float jusqu_a_m = 0.0;   // pendant l'annonce : le plus loin où ils sont allés
uniform float front_m = -1.0;    // la vague est partie : son rayon ; sinon -1
uniform float force = 0.0;
uniform vec2 milieu = vec2(0.0); // le milieu du lac, vu de l'oiseau
uniform float lac_m = 35.0;      // rive comprise : jamais dans le vide

varying vec2 ici;

void vertex() {
	ici = VERTEX.xz;
}

void fragment() {
	float r = length(ici);
	float usure = texture(bruit, ici * 0.09).r;
	float grain = texture(bruit, ici * 0.31).r;
	r += (usure - 0.5) * 0.9;
	float trait = 0.0;
	if (front_m < 0.0) {
		// Bord net devant, traînée derrière : on voit dans quel sens ça court.
		float x = fract((r - course_m) / pas_m);
		trait = pow(x, 5.0) * smoothstep(1.0, 0.94, x) * smoothstep(jusqu_a_m + 0.5, jusqu_a_m - 1.0, r) * smoothstep(1.2, 2.6, r);
	} else {
		float d = r - front_m;
		trait = d > 0.0 ? exp(-d * 0.75) : exp(d * 1.6) * 0.8;
	}
	trait *= mix(0.35, 1.0, smoothstep(0.25, 0.6, grain)) * smoothstep(rayon_max, rayon_max * 0.8, r)
		* smoothstep(lac_m, lac_m - 1.5, length(ici - milieu));
	ALBEDO = mix(braise, vif, trait) * 1.7;
	ALPHA = clamp(trait * force, 0.0, 1.0);
}
