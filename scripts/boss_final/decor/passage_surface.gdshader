shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_opaque;
// La surface d'un passage : une nappe sombre qui ondule lentement et, derrière, le lieu
// d'arrivée. On le voit en profondeur : il glisse quand on se déplace, comme à une fenêtre.
// COLOR.r : la distance au bord, de 0 à 1 m.

uniform sampler2D vue : source_color, filter_linear_mipmap, repeat_enable;    // le lieu, 768 x 768
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;                // encre.png
uniform vec3 teinte : source_color = vec3(0.7, 0.85, 1.0);
uniform vec2 milieu = vec2(0.0, 2.5);     // le milieu du passage, en mètres
uniform float largeur_vue = 9.0;          // ce que l'image couvre, en mètres
uniform float recul = 2.6;                // à quelle profondeur elle se trouve
uniform float eclairs = 0.0;              // 0 : aucun ; 1 : la foudre
uniform float eveil : hint_range(0.0, 1.0) = 1.0;    // 0 : endormi, presque noir
uniform float ouverture : hint_range(0.0, 1.0) = 1.0;

varying vec3 ici;
varying vec3 oeil;

void vertex() {
	ici = VERTEX;
	oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// Un éclair : bref, puis plus rien ; jamais deux fois au même endroit.
vec3 foudre(vec2 p, float t) {
	float k = floor(t / 2.7);
	float g = fract(sin(k * 91.7) * 4375.5);
	float x = fract(t / 2.7) * 2.7 - g * 1.4;
	float force = x < 0.0 ? 0.0 : exp(-x * 8.0) + 0.6 * exp(-abs(x - 0.17) * 20.0);
	float zig = (texture(bruit, vec2(p.y * 0.28 + g, g)).b - 0.5) * 0.55 + (texture(bruit, vec2(p.y * 1.1, g + 0.3)).a - 0.5) * 0.14;
	float fil = abs(p.x - (g - 0.5) * 0.7 - zig);
	float bas = smoothstep(-0.22, -0.10, p.y);
	return (vec3(1.0, 0.96, 0.74) * smoothstep(0.012, 0.0, fil) * 1.5 + vec3(0.55, 0.52, 0.62) * exp(-fil * 7.0) * 0.6) * force * bas;
}

void fragment() {
	float t = TIME;
	float au_bord = COLOR.r;
	vec4 n = texture(bruit, ici.xy * 0.10 + vec2(t * 0.006, -t * 0.009));
	vec4 n2 = texture(bruit, ici.xy * 0.21 - vec2(t * 0.011, t * 0.004));
	vec2 onde = vec2(n.b - 0.5, n2.a - 0.5);
	vec3 d = ici - oeil;
	vec2 p = (ici.xy - milieu + clamp(d.xy / max(abs(d.z), 0.4), -1.5, 1.5) * recul) / (largeur_vue * 0.5);
	p.x *= sign(-d.z);                         // de derrière aussi, la gauche reste à gauche
	p += onde * (0.035 + 0.30 * exp(-au_bord * 7.0));
	vec3 c = texture(vue, vec2(p.x, clamp(-p.y, -0.98, 0.98)) * 0.5 + 0.5).rgb;
	c = mix(c, c * c * 3.4, 0.55) * 0.8;
	c += eclairs * (foudre(p, t) + c * foudre(vec2(0.02, 0.0), t));
	// Des voiles sombres passent devant, et le bord se perd dans le noir.
	c *= 0.62 + 0.75 * n.a * n2.b + 0.25 * n2.a;
	c *= mix(0.05, 1.0, smoothstep(0.04, 0.60, au_bord + (n.b - 0.5) * 0.25));
	// De loin, il brille davantage : on doit le trouver d'un coup d'œil dans l'arène.
	float loin = smoothstep(9.0, 32.0, length(d));
	c *= 1.0 + 1.5 * loin;
	// L'ourlet déchiré, à la couleur du lieu.
	float ourlet = au_bord + (n2.b - 0.5) * 0.26 + (n.g - 0.3) * 0.08;
	float vie = smoothstep(0.25, 0.75, n2.a + n.b * 0.4);     // il brille par endroits, et ça se déplace
	c += teinte * (exp(-abs(ourlet - 0.02) * 42.0) * (0.12 + 0.75 * vie) + exp(-max(ourlet, 0.0) * mix(8.0, 3.0, loin)) * mix(0.16, 0.55, loin));
	ALBEDO = c * mix(0.10, 1.0, eveil);
	ALPHA = smoothstep(-0.10, 0.0, ourlet) * smoothstep(1.0 - ouverture - 0.05, 1.0 - ouverture + 0.05, au_bord + 0.05 * ouverture);
}
