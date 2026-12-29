// Les flèches d'une volée : elles tombent, se plantent en tremblant, restent, puis s'enfoncent.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "volee.gdshaderinc"

uniform sampler2D habit : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0);
uniform float cote = 1.0;       // 1 : la pointe du modèle est vers +Y ; -1 : vers -Y
uniform float reste_s = 4.0;
uniform float pointe_m = 0.37;  // du milieu du modèle à sa pointe

void vertex() {
	VERTEX.yz *= cote;  // un demi-tour, si besoin
	NORMAL.yz *= cote;
	float t = age - INSTANCE_CUSTOM.x;
	float monte = INSTANCE_CUSTOM.z;
	float taille = length(MODEL_MATRIX[1].xyz);
	float tremble = monte > 0.5 ? 0.0 : step(0.0, t) * sin(t * 75.0) * exp(-t * 8.0) * 0.13;
	float fin = reste_s * mix(0.7, 1.0, INSTANCE_CUSTOM.y);
	float enfonce = monte > 0.5 ? 0.0 : smoothstep(fin, fin + 0.6, t);
	float vue = max(en_vol(t, monte), (1.0 - step(0.5, monte)) * step(0.0, t)) * (1.0 - step(0.999, enfonce));
	VERTEX.x += (pointe_m - VERTEX.y) * tremble;
	VERTEX.y += (avance(t, monte) + enfonce * 0.9) / max(taille, 0.001);
	VERTEX *= vue;
}

void fragment() {
	ALBEDO = texture(habit, UV).rgb * couleur;
	ROUGHNESS = 0.9;
}
