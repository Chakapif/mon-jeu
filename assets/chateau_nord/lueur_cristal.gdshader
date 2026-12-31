shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// La lueur ronde autour du cristal d'une tour du dôme (scenes/chateau_nord/lueur_cristal.tscn), toujours face à la vue.
// Le rond passe par ALPHA, pas par ALBEDO : l'image est noire et opaque hors du rond, et la brume y dessinait un carré pâle.

uniform sampler2D image : filter_linear_mipmap, repeat_disable;
uniform vec3 teinte : source_color = vec3(0.6, 0.34, 1.0);
uniform float force = 0.55;
uniform float efface_de_pres_m = 15.0;
uniform float entiere_a_m = 60.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	ALBEDO = teinte;
	ALPHA = texture(image, UV).r * force * smoothstep(efface_de_pres_m, entiere_a_m, length(VERTEX));
}
