// Ce que voit le héros étourdi : l'image se dédouble à peine et se brouille, surtout au bord,
// et va avec son souffle. Le milieu reste lisible : les attaques aussi. Posé par vue_troublee.gd.
shader_type canvas_item;

uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float force = 0.0;      // de 0 à 1
uniform float flou = 1.5;
uniform float double_px = 4.0;
uniform float bord_sombre = 0.3;

void fragment() {
	float bord = smoothstep(0.2, 0.75, length(SCREEN_UV - 0.5));
	float ici = force * mix(0.4, 1.0, bord);
	vec2 ecart = vec2(1.0, 0.35) * double_px * ici * SCREEN_PIXEL_SIZE;
	vec3 vue = 0.5 * (textureLod(ecran, SCREEN_UV + ecart, flou * ici).rgb
		+ textureLod(ecran, SCREEN_UV - ecart, flou * ici).rgb);
	COLOR = vec4(vue * (1.0 - bord_sombre * force * bord), 1.0);
}
