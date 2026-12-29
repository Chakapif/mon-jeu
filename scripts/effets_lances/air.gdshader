// L'air plié : une onde de choc qui passe, ou l'air tordu autour de l'aimant. Relit
// l'image déjà dessinée : à couper d'abord si le jeu ralentit (« air » dans
// effets_lances.json). Dessiné avant le reste de l'effet, qui reste donc droit.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://scripts/ciel_relu.gdshaderinc"

uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear;
uniform float force = 0.0;
uniform float recul = 0.0;   // mètres derrière le centre : rien n'y plie ce qui est devant
uniform float front = -1.0;  // place de l'onde, 0 à 1 ; négatif : torsion d'aimant

varying vec2 p;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	p = VERTEX.xy * 2.0;
	float loin = max(-(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z, 0.1);
	VERTEX = vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz) * (1.0 + recul / loin), -recul);
}

void fragment() {
	float r = length(p);
	float voile = 1.0 - smoothstep(0.7, 1.0, r);
	vec2 vu;
	float lueur = 0.0;
	if (front >= 0.0) {
		float x = (r - front) / 0.10;
		float onde = exp(-x * x) * sign(x) * sqrt(abs(x) + 0.0001);
		vu = p * (1.0 - onde * 0.16 * force * voile);
		lueur = exp(-x * x * 2.0) * force * 0.05 * voile;
	} else {
		float pli = force * voile * voile * (1.0 - smoothstep(0.0, 0.9, r));
		// Des rides courent vers le centre, où tout tourne et se resserre.
		float ride = sin(r * 26.0 + TIME * 17.0) * voile * smoothstep(0.05, 0.35, r) * force;
		float a = pli * 0.95;
		vu = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p * (1.0 + pli * 0.55 + ride * 0.022);
		lueur = ride * 0.012;
	}
	// D'un écart dans le carré à un écart à l'écran.
	vec2 ecart = vu - p;
	vec2 sur_ecran = ecart.x * dFdx(SCREEN_UV) / dFdx(p.x) + ecart.y * dFdy(SCREEN_UV) / dFdy(p.y);
	vec3 relu = textureLod(ecran, clamp(SCREEN_UV + sur_ecran, vec2(0.002), vec2(0.998)), 0.0).rgb;
	ALBEDO = relu * (1.0 + lueur * 4.0);
	ALPHA = smoothstep(0.0, 0.12, voile) * hors_du_ciel(relu);
}
