shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Fumée, brume ou nuage au loin, sur une grande surface : deux bruits qui glissent l'un
// sur l'autre. Éclairée par le bas ou par le haut (deux couleurs). Le bord se dissipe, et
// la surface s'efface quand la caméra s'en approche : elle ne bouche jamais la vue.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec4 couleur_bas : source_color = vec4(0.5, 0.2, 0.08, 0.5);
uniform vec4 couleur_haut : source_color = vec4(0.1, 0.09, 0.09, 0.5);
uniform vec2 tuiles = vec2(4.0, 1.0);
uniform vec2 derive = vec2(0.004, 0.02);
// En dessous de « vide », rien ; au-dessus de « plein », tout.
uniform float vide = 0.42;
uniform float plein = 0.72;
uniform float densite : hint_range(0.0, 1.0) = 1.0;
// Vrai : une nappe à plat, effacée vers son bord. Faux : un rideau, effacé en haut et en bas.
uniform bool nappe = false;

varying vec3 vue;

void vertex() {
	vue = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * tuiles;
	float y = UV.y * 2.0;  // le tour d'un CylinderMesh ne va que de 0 à 0,5
	float a = texture(bruit, uv + derive * TIME).r;
	float b = texture(bruit, uv * 2.3 - derive * TIME * 0.7 + a * 0.18).r;
	float n = a * 0.65 + b * 0.35;
	float bord = nappe ? 1.0 - smoothstep(0.25, 0.5, length(UV - 0.5)) : smoothstep(0.0, 0.22, y) * smoothstep(1.0, 0.8, y);
	float haut = nappe ? smoothstep(vide, plein + 0.1, b) : 1.0 - y;
	vec4 c = mix(couleur_bas, couleur_haut, clamp(haut + (b - 0.5) * 0.5, 0.0, 1.0));
	ALBEDO = c.rgb * mix(0.7, 1.2, b);
	ALPHA = c.a * smoothstep(vide, plein, n) * bord * densite * smoothstep(3.0, 14.0, length(vue));
}
