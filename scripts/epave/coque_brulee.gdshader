shader_type spatial;
// La coque de l'épave : métal sombre, taché de suie et rayé. Le côté qui a touché le sol
// (+X du modèle) est plus noir. Le bruit est pris sur trois plans : la coque n'a pas d'UV utiles.

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(0.085, 0.10, 0.12);
uniform float brule_devant : hint_range(0.0, 1.0) = 0.8;

varying vec3 ici;
varying vec3 normale;

void vertex() {
	ici = VERTEX;
	normale = NORMAL;
}

vec4 trois_plans(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	return texture(bruit, p.yz) * w.x + texture(bruit, p.xz) * w.y + texture(bruit, p.xy) * w.z;
}

void fragment() {
	vec4 gros = trois_plans(ici * 0.16, normale);
	vec4 fin = trois_plans(ici * 1.4, normale);
	float devant = smoothstep(-1.5, 4.0, ici.x);
	float suie = clamp(smoothstep(0.38, 0.72, gros.r * 0.7 + fin.g * 0.3) + devant * brule_devant * 0.55, 0.0, 1.0);
	float rayure = smoothstep(0.80, 0.9, fin.b) * (1.0 - suie);
	vec3 couleur = mix(teinte, vec3(0.016, 0.014, 0.012), suie);
	couleur = mix(couleur, vec3(0.42, 0.44, 0.47), rayure * 0.55);
	ALBEDO = couleur * (0.85 + 0.3 * fin.r);
	METALLIC = mix(0.75, 0.15, suie);
	ROUGHNESS = clamp(mix(0.36, 0.92, suie) - rayure * 0.15, 0.0, 1.0);
}
