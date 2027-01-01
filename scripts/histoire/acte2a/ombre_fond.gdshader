shader_type spatial;
// Avant ombre.gdshader : ne dessine rien, retient seulement où est l'ombre. On voit le décor
// au travers d'elle, mais pas son propre dos.
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled;

uniform sampler2D image : source_color, hint_default_white;
uniform float presence = 1.0;
uniform vec2 efface = vec2(1.0, 3.0);

varying float la;

void vertex() {
	la = COLOR.a * presence;
}

void fragment() {
	if (la < 0.02 || -VERTEX.z < mix(efface.x, efface.y, 0.3) || texture(image, UV).a < 0.4) {
		discard;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
