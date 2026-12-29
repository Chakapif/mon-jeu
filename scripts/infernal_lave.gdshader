shader_type spatial;
// La lave de l'infernal vit : par-dessus ses fentes (« next_pass » de sa matière), des coulées plus
// chaudes glissent vers le bas et son feu respire. L'image dit où sont les fentes ; le bruit bouge.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D fentes : source_color, filter_linear_mipmap;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 milieu = vec3(0.3, 1.0, 0.1);
uniform vec3 coeur = vec3(0.9, 1.0, 0.75);
uniform float force = 1.0;

varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	vec3 lu = texture(fentes, UV).rgb;
	float chaud = max(lu.r, lu.g);
	vec2 ici = vec2(place.x + place.z * 0.8, place.y);
	float a = texture(bruit, ici * 0.55 + vec2(0.02, 0.11) * TIME).r;
	float b = texture(bruit, ici * 1.35 + vec2(-0.05, 0.19) * TIME).b;
	float coule = smoothstep(0.50, 0.95, a * 0.6 + b * 0.75);
	float souffle = 0.6 + 0.4 * sin(TIME * 1.9 + place.y * 2.0);
	ALBEDO = mix(milieu, coeur, coule) * smoothstep(0.25, 0.9, chaud) * (coule * 1.5 + souffle * 0.25) * force;
}
