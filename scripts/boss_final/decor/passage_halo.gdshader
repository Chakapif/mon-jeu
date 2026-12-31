shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never, fog_disabled;
// La lueur autour d'un passage : à peine visible de près, elle le signale de loin.
// Sans brume : elle s'ajouterait sur tout le carré qui porte la lueur, bords compris.

uniform vec3 teinte : source_color = vec3(0.7, 0.85, 1.0);
uniform float force = 0.5;

varying float loin;

void vertex() {
	loin = smoothstep(7.0, 32.0, distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float souffle = 0.88 + 0.12 * sin(TIME * 0.7);
	// La force passe par ALPHA, pas par ALBEDO : hors du rond, ALPHA vaut 0 et rien ne s'ajoute, quoi que
	// l'image fasse ensuite aux couleurs. Avec un ALBEDO noir, le carré entier s'éclaircissait.
	ALBEDO = teinte;
	ALPHA = clamp(force * souffle * mix(0.18, 1.0, loin) * pow(max(1.0 - r, 0.0), 2.2), 0.0, 1.0);
}
