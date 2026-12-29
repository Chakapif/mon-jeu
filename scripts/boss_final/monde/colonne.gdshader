shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Une colonne d'eau, de vent ou de lumière au-dessus d'un autel : on la voit de loin. Des
// voiles qui montent, pleins de face et effacés par la tranche : jamais un cylindre.

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec4 couleur : source_color = vec4(0.6, 0.85, 1.0, 0.6);
uniform float monte_m_s = 1.6;
uniform float hauteur_m = 14.0;
uniform float presence : hint_range(0.0, 1.0) = 1.0;

varying vec3 vue;

void vertex() {
	vue = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float haut = 1.0 - UV.y;
	float y = haut * hauteur_m - TIME * monte_m_s;
	float a = texture(bruit, vec2(UV.x + y * 0.012, y * 0.05)).r;
	float b = texture(bruit, vec2(UV.x * 2.0 - y * 0.02 + a * 0.2, y * 0.13)).r;
	float voile = smoothstep(0.42, 0.66, a * 0.5 + b * 0.5);
	float filet = pow(1.0 - clamp(abs(a - b) * 9.0, 0.0, 1.0), 2.0);
	float face = pow(abs(dot(normalize(NORMAL), normalize(vue))), 1.5);
	ALBEDO = couleur.rgb * mix(0.75, 1.5, filet);
	ALPHA = couleur.a * presence * face * (0.18 + 0.6 * voile + 0.5 * filet) * smoothstep(0.0, 0.05, haut) * smoothstep(1.0, 0.45, haut);
}
