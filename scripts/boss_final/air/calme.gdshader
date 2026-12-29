// Derrière un mur, le vent ne passe pas : la poussière posée au sol et celle en l'air sont
// immobiles, quand tout file autour. « grains » : un par instance, INSTANCE_CUSTOM : sa
// hauteur, puis des tirages.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 poudre : source_color = vec3(0.66, 0.66, 0.62);
uniform bool grains = false;
uniform float force = 0.0;

varying vec2 place;
varying float vif;

void vertex() {
	place = VERTEX.xz;
	vif = force;
	if (grains) {
		vec4 t = INSTANCE_CUSTOM;
		// Plus serrés près du sol.
		vec3 ici = MODEL_MATRIX[3].xyz + vec3(0.25 * sin(t.z * TAU), 0.05 + 2.5 * t.x * t.x, 0.25 * cos(t.w * TAU));
		vif *= 1.0 - 0.6 * t.x;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(ici, 1.0));
		VERTEX = vec3(VERTEX.xy * mix(0.05, 0.12, t.z), 0.0);
	}
}

void fragment() {
	float voile;
	if (grains) {
		float rond = max(1.0 - length(UV * 2.0 - 1.0), 0.0);
		voile = vif * rond * 0.9;
	} else {
		// Posée : elle ne bouge plus.
		float n = texture(bruit, place * 0.21).r;
		float fin = texture(bruit, place * 0.9).b;
		voile = vif * smoothstep(0.35, 0.7, n) * (0.30 + 0.35 * fin);
	}
	ALBEDO = poudre * voile;
	ALPHA = voile;
}
