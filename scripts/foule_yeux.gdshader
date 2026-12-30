shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// La peau de tous les jours, et deux gros yeux rouges. Les yeux sont peints dans le coin de
// la texture : c'est à cela qu'on les reconnaît. Leur couleur se voit dans le noir, sans lampe.

uniform sampler2D peau : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 teinte : source_color = vec4(1.0);
uniform float rugosite = 0.75;
uniform vec4 rouge : source_color = vec4(1.0, 0.1, 0.03, 1.0);
uniform float grossis_m = 0.02;
uniform float coin = 0.965;

varying float oeil;

void vertex() {
	oeil = step(coin, UV.x) * step(coin, UV.y);
	VERTEX += NORMAL * grossis_m * oeil;
}

void fragment() {
	ALBEDO = texture(peau, UV).rgb * teinte.rgb * (1.0 - oeil);
	ROUGHNESS = rugosite;
	EMISSION = rouge.rgb * oeil;
}
