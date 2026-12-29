shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// La pluie : une boîte de traits qui suit la caméra et reboucle sur elle-même. Un seul dessin.
// Les traits s'effacent sous les toits (deux rectangles) et près de l'œil.

uniform float horloge = 0.0;
uniform float force = 1.0;
uniform vec3 boite = vec3(30.0, 18.0, 30.0);
uniform vec3 vent = vec3(6.2, -21.0, 3.4);     // m/s
uniform vec3 teinte : source_color = vec3(0.52, 0.6, 0.72);
uniform vec4 toit_a = vec4(0.0);  // x min, z min, x max, z max
uniform vec4 toit_b = vec4(0.0);
uniform vec2 toits_y = vec2(0.0);  // hauteur sous laquelle on est à l'abri
uniform float longueur = 0.78;

varying float vu;

bool abrite(vec3 p, vec4 t, float h) {
	return p.y < h && p.x > t.x && p.z > t.y && p.x < t.z && p.z < t.w;
}

void vertex() {
	vec4 soi = INSTANCE_CUSTOM;
	float vite = 0.85 + 0.3 * soi.w;
	vec3 ici = soi.xyz * boite + vent * vite * horloge;
	vec3 oeil = INV_VIEW_MATRIX[3].xyz;
	ici = mod(ici - oeil + boite * 0.5, boite) - boite * 0.5 + oeil;
	vec3 sens = normalize(vent);
	vec3 large = normalize(cross(sens, ici - oeil));
	float loin = distance(ici, oeil);
	vec3 p = ici + sens * VERTEX.y * longueur * vite + large * VERTEX.x * (0.0008 + loin * 0.00072);  // un point d'écran, jamais un bâton
	vu = smoothstep(0.7, 2.6, loin) * (1.0 - smoothstep(boite.x * 0.36, boite.x * 0.5, loin));
	if (abrite(ici, toit_a, toits_y.x) || abrite(ici, toit_b, toits_y.y) || soi.w > force) {
		vu = 0.0;
	}
	VERTEX = p;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float bout = smoothstep(0.0, 0.35, UV.y) * (1.0 - smoothstep(0.65, 1.0, UV.y));
	ALBEDO = teinte * bout * vu * 0.21;
}
