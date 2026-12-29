shader_type canvas_item;
render_mode unshaded;
// La distance au vide le plus proche, en deux passages. Au départ, le sol est blanc et le
// vide noir. En travers : la distance au vide sur la même ligne. En long : la plus courte
// des distances, ligne par ligne.

uniform sampler2D image : hint_screen_texture, filter_linear, repeat_disable;
uniform bool en_long = false;

const int PAS = 16;    // comme dans bords_dalle.gd

// Entre deux morceaux de sol, un point isolé peut rester noir : la moyenne l'ignore.
bool vide(vec2 uv, vec2 demi) {
	return texture(image, uv + demi).r + texture(image, uv - demi).r < 1.0;
}

void fragment() {
	vec2 point = SCREEN_PIXEL_SIZE;
	float loin = 1.0;
	if (en_long) {
		for (int i = -PAS; i <= PAS; i++) {
			float ecart = float(i) / float(PAS);
			float travers = texture(image, SCREEN_UV + vec2(0.0, ecart * float(PAS) * point.y)).r;
			loin = min(loin, length(vec2(travers, ecart)));
		}
	} else {
		for (int i = 0; i <= PAS; i++) {
			vec2 pas = vec2(float(i) * point.x, 0.0);
			if (vide(SCREEN_UV + pas, point * 0.5) || vide(SCREEN_UV - pas, point * 0.5)) {
				loin = float(i) / float(PAS);
				break;
			}
		}
	}
	COLOR = vec4(vec3(loin), 1.0);
}
