// L'air que la lame fend quand il tournoie : un ruban mince, vif contre l'acier, qui s'effiloche
// derrière lui. Jamais un arc plein : on voit l'ennemi à travers.
//   UV.x : 1 contre la lame, 0 au bout de la traîne ; UV.y : du dedans au tranchant
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.71, 0.73, 0.75);
uniform float age = 0.0;
uniform float tour = 0.0;       // en radians, pour que UV.x = 1 soit sur la main qui tient la lame
uniform float fin_a = 1000.0;
uniform float opacite = 0.55;

varying float reste;

void vertex() {
	float c = cos(tour);
	float s = sin(tour);
	VERTEX.xz = vec2(VERTEX.x * c - VERTEX.z * s, VERTEX.x * s + VERTEX.z * c);
	reste = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(fin_a - 0.05, fin_a + 0.15, age))
		* smoothstep(1.0, 3.0, distance(CAMERA_POSITION_WORLD, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz));
}

void fragment() {
	// Des filets étirés dans le sens du coup, plus serrés vers le tranchant.
	float n = texture(nuages, vec2(UV.x * 0.35 - age * 0.4, UV.y * 1.7)).r;
	float fin = texture(nuages, vec2(UV.x * 0.8 - age * 0.9, UV.y * 4.3 + 0.3)).r;
	float filets = smoothstep(0.42, 0.75, n * 0.55 + fin * 0.45 + 0.22 * UV.y);
	float traine = pow(UV.x, 2.2);
	float tranchant = smoothstep(0.80, 0.95, UV.y) * (1.0 - smoothstep(0.96, 1.0, UV.y)) * pow(UV.x, 4.0);
	float a = clamp((filets * traine * smoothstep(0.0, 0.35, UV.y) * 0.8 + tranchant) * opacite * reste, 0.0, 1.0);
	ALBEDO = teinte * (0.55 + 0.75 * tranchant) * a;
	ALPHA = a * 0.75;
}
