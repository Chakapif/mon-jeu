shader_type spatial;
// Les brins de foudre du chevalier : ceux du col, des bras et de l'épée. Chacun a son numéro
// dans UV.x, et UV.y va de sa racine (0) à sa pointe (1). Ils ondulent, paraissent et
// s'effacent l'un après l'autre, en fondu : rien ne clignote.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 teinte : source_color = vec3(0.8, 0.9, 1.0);
uniform vec3 seconde : source_color = vec3(0.8, 0.9, 1.0);
uniform float force = 3.0;
// 1 : une boule pleine et blanche, le cœur et le col ; 0 : des brins.
uniform float plein : hint_range(0.0, 1.0) = 0.0;
uniform float energie : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	float brin = UV.x * 32.0;
	vec3 sens = sin(vec3(5.1, 6.3, 4.4) * TIME + vec3(1.7, 3.1, 5.3) * brin + UV.y * vec3(9.0, 7.0, 11.0));
	VERTEX += sens * 0.045 * UV.y * (1.0 - plein);
}

void fragment() {
	float brin = floor(UV.x * 32.0);
	float vie = smoothstep(-0.55, 0.35, sin(TIME * (1.6 + 0.13 * mod(brin, 7.0)) + brin * 2.4));
	vie = mix(vie, 1.0, plein);
	float pointe = UV.y * (1.0 - plein);
	vec3 couleur = mix(teinte, seconde, mod(brin, 2.0));
	ALBEDO = mix(vec3(1.0), couleur, 0.15 + 0.6 * pointe) * force;
	float pres = smoothstep(2.0, 4.0, length(VERTEX));
	ALPHA = clamp(vie * 1.4, 0.0, 1.0) * energie * pres * (1.0 - 0.35 * pointe);
}
