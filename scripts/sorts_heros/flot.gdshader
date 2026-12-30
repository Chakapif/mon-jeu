// Les flèches du flot : elles filent, se plantent en tremblant, restent un instant, puis rentrent.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "flot.gdshaderinc"

uniform sampler2D habit : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0);
uniform float cote = 1.0;       // 1 : la pointe du modèle est vers +Y ; -1 : vers -Y
uniform float reste_s = 1.6;
uniform float pointe_m = 0.37;  // du milieu du modèle à sa pointe
uniform float plantee_m = 0.12;

void vertex() {
	VERTEX.yz *= cote;  // un demi-tour, si besoin
	NORMAL.yz *= cote;
	float t = age - INSTANCE_CUSTOM.x;
	float loin = INSTANCE_CUSTOM.z;
	float plantee = t - loin / vitesse;
	float tremble = step(0.0, plantee) * sin(plantee * 75.0) * exp(-plantee * 9.0) * 0.12;
	float rentre = smoothstep(reste_s * mix(0.7, 1.0, INSTANCE_CUSTOM.y), reste_s + 0.3, plantee);
	VERTEX.x += (pointe_m - VERTEX.y) * tremble;
	VERTEX.y += rentre * 0.8 - pointe_m;
	float taille = max(length(MODEL_MATRIX[1].xyz), 0.001);
	float d = parcouru(t, loin);
	vec3 ici = place(d, INSTANCE_CUSTOM);
	vec3 sens = normalize(place(d + 0.05, INSTANCE_CUSTOM) - place(d - 0.05, INSTANCE_CUSTOM));
	// Couchée sur sa courbe, la pointe devant.
	VERTEX = vec3(VERTEX.x, 0.0, VERTEX.z) + sens * VERTEX.y + (ici + sens * plantee_m * step(0.0, plantee)) / taille;
	VERTEX *= step(0.0, t) * (1.0 - step(0.999, rentre));
}

void fragment() {
	ALBEDO = texture(habit, UV).rgb * couleur;
	ROUGHNESS = 0.9;
}
