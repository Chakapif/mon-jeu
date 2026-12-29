shader_type canvas_item;
// Le voile d'un monde qui se déchire (voile.gd). « part » : 0 fermé, 1 disparu.
uniform sampler2D bruit : repeat_enable, filter_linear;
uniform vec4 couleur : source_color;
uniform vec4 bord : source_color;
uniform float part : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0 / (SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y), 1.0);
	float a = texture(bruit, p * 0.55 + vec2(0.0, part * 0.25)).r;
	float b = texture(bruit, p * 1.7 - vec2(part * 0.2, 0.0)).r;
	float n = a * 0.7 + b * 0.3 + length(p) * 0.55;
	float seuil = part * 1.75;
	float reste = smoothstep(seuil - 0.28, seuil + 0.10, n);
	float lisere = reste * (1.0 - smoothstep(seuil + 0.02, seuil + 0.22, n));
	COLOR = vec4(mix(couleur.rgb * mix(0.55, 1.35, b), bord.rgb, lisere * 0.8), reste * (1.0 - smoothstep(0.9, 1.0, part)));
}
