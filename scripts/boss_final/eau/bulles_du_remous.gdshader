// Les bulles d'un remous : un bord clair, un reflet, presque rien au milieu.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "remous.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

varying float dense;

void vertex() {
	float u;
	vec3 ici = NODE_POSITION_WORLD + trajet(MODEL_MATRIX[3].xyz - NODE_POSITION_WORLD, INSTANCE_CUSTOM, u);
	float gros = mix(0.05, 0.26, pow(INSTANCE_CUSTOM.y, 4.0)) * (geste == 2 ? 0.75 : 1.0);
	// Une bulle qui file s'allonge un peu, et toutes tremblent.
	gros *= 1.0 + 0.15 * sin(TIME * 11.0 + INSTANCE_CUSTOM.x * 40.0);
	if (age >= 0.0) {
		dense = 1.0 - u * u;
	} else {
		dense = step(INSTANCE_CUSTOM.w, 0.25 + 0.75 * part)
			* (geste == 2 ? 1.0 : smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(0.85, 1.0, u)));
	}
	dense *= reste * smoothstep(1.0, 3.0, distance(CAMERA_POSITION_WORLD, ici));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
	VERTEX = vec3(VERTEX.xy * gros * 2.0 * step(0.001, dense), 0.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float bord = smoothstep(0.55, 0.9, r) * (1.0 - smoothstep(0.92, 1.0, r));
	float haut = 0.45 + 0.55 * smoothstep(0.4, -0.9, p.y);
	float reflet = 1.0 - smoothstep(0.05, 0.22, length(p - vec2(-0.35, -0.42)));
	float contre = 0.4 * (1.0 - smoothstep(0.05, 0.3, length(p - vec2(0.4, 0.5))));
	float dedans = (1.0 - smoothstep(0.85, 1.0, r)) * 0.08;
	vec3 clair = geste == 2 ? couleur * 1.15 : vec3(0.62, 0.86, 0.92);
	vec3 vif = geste == 2 ? mix(vec3(1.0), couleur, 0.3) : vec3(1.0);
	ALBEDO = (clair * (bord * haut * 0.8 + dedans + contre) + vif * reflet) * dense;
	ALPHA = clamp(bord * haut * 0.75 + dedans + reflet, 0.0, 1.0) * dense * 0.85;
}
