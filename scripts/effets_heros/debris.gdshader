// Petits morceaux solides (os, pierre) arrachés par un coup : ils tournent, retombent et
// restent un instant au sol. Éclairés comme le reste du décor.
// Mêmes instances que gerbe.gdshader ; ici, la « largeur » est la taille du morceau.
shader_type spatial;
render_mode shadows_disabled, skip_vertex_transform, specular_disabled;

uniform float age = 0.0;
uniform float gravite = 14.0;
uniform float frein = 1.2;
uniform float sol = -1000.0;
uniform vec3 couleur : source_color = vec3(0.72, 0.67, 0.56);

varying float teinte;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	float k = clamp(t / INSTANCE_CUSTOM.x, 0.0, 1.0);
	float alea = INSTANCE_CUSTOM.z;
	vec3 p = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * (1.0 - exp(-frein * t)) / frein;
	p.y -= 0.5 * gravite * t * t;
	float au_sol = step(p.y, sol + 0.02);
	p.y = max(p.y, sol + 0.02);
	// Il ne tourne plus une fois posé.
	float angle = alea * TAU + mix(t * mix(9.0, 22.0, fract(alea * 7.3)), alea * 5.0, au_sol);
	vec3 axe = normalize(vec3(fract(alea * 3.7) - 0.5, fract(alea * 5.9) - 0.5, fract(alea * 11.1) - 0.45));
	float c = cos(angle);
	float s = sin(angle);
	float taille = INSTANCE_CUSTOM.y * step(0.00001, t) * (1.0 - smoothstep(0.75, 1.0, k));
	vec3 forme = VERTEX * vec3(0.55, mix(0.7, 1.7, fract(alea * 13.7)), 0.4) * taille;
	p += forme * c + cross(axe, forme) * s + axe * dot(axe, forme) * (1.0 - c);
	vec3 n = NORMAL * c + cross(axe, NORMAL) * s + axe * dot(axe, NORMAL) * (1.0 - c);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	teinte = mix(0.6, 1.1, fract(alea * 17.9));
}

void fragment() {
	ALBEDO = couleur * teinte;
	ROUGHNESS = 1.0;
}
