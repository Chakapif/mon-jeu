// Les éclats d'os cassé, placés un par un par effets_os.gd : ceux d'un coup, ceux d'une mort.
// INSTANCE_CUSTOM.x : le tirage de chacun ; il choisit sa forme (fragments_os.gd) et sa teinte.
shader_type spatial;
render_mode shadows_disabled, specular_disabled;

uniform vec3 couleur : source_color = vec3(0.61, 0.55, 0.43);

varying float tirage;
varying float cassure;
varying float ombre;

void vertex() {
	tirage = INSTANCE_CUSTOM.x;
	// Une seule des quatre formes reste.
	VERTEX *= 1.0 - step(0.5, abs(COLOR.r * 3.0 - floor(fract(tirage * 7.77) * 3.999)));
	cassure = COLOR.g;
	ombre = 0.72 + 0.28 * normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	// Ivoire sale, un peu différent pour chacun ; la cassure est brune, comme la moelle séchée.
	vec3 os = couleur * mix(0.6, 1.0, fract(tirage * 17.9)) * mix(vec3(1.0), vec3(1.0, 0.9, 0.74), fract(tirage * 5.3));
	ALBEDO = mix(os * ombre, os * vec3(0.46, 0.33, 0.24), cassure);
	ROUGHNESS = 1.0;
}
