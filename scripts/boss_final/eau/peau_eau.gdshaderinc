// La peau de la grande boule d'eau : ce que ses deux faces ont en commun. Deux matières
// et non une : la face du fond doit se dessiner avant tout le reste, celle de devant après.
uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 profond : source_color = vec3(0.012, 0.05, 0.07);
uniform vec3 clair : source_color = vec3(0.32, 0.55, 0.6);
uniform vec3 ciel : source_color = vec3(0.55, 0.62, 0.7);
uniform float jour = 1.0;

varying vec3 sens;
varying vec3 vue;

void vertex() {
	sens = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz;
	vue = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Le bruit posé sans couture sur la sphère. [flou] : le détail qu'on laisse de côté.
float houle(vec3 n, float taille, vec2 glisse, float flou) {
	vec3 part = pow(abs(n), vec3(4.0));
	part /= part.x + part.y + part.z;
	return textureLod(bruit, n.zy * taille + glisse, flou).r * part.x
		+ textureLod(bruit, n.xz * taille + glisse, flou).r * part.y
		+ textureLod(bruit, n.xy * taille - glisse, flou).r * part.z;
}
