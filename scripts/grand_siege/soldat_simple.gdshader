shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Les soldats entrés dans la place, loin du héros (flot.gd) : le maillage figé de la foule, marché et
// frappé ici. Chacun a sa place et sa direction dans sa matrice ; même lumière que foule.gdshader.
//
// INSTANCE_CUSTOM : x = le pas (radians), y = 0 à l'arrêt, 1 en marche, z = le coup (0 : levé, 1 :
// abattu), w = la chute (0 : debout, 1 : à terre).

uniform float clarte = 0.55;
uniform vec3 lisere : source_color = vec3(0.33, 0.44, 0.6);
uniform float hanche = 0.92;      // m
uniform vec3 ambiance = vec3(0.13, 0.21, 0.38);
uniform vec3 lune = vec3(0.35, 0.53, 0.98);
uniform vec3 lune_ou = vec3(-0.62, 0.50, -0.60);
uniform vec3 feu = vec3(0.0);     // la lueur des torches de la cour, la même partout (flot.gd)

varying vec3 recue;
varying float dos;

void vertex() {
	vec3 p = VERTEX;
	float hasard = fract(MODEL_MATRIX[3].x * 0.37 + float(INSTANCE_ID) * 0.618);
	float bas = clamp((hanche - p.y) / hanche, 0.0, 1.0);
	float cote = p.x < 0.0 ? 1.0 : -1.0;
	float vit = INSTANCE_CUSTOM.y;
	p.z += sin(INSTANCE_CUSTOM.x) * cote * bas * 0.48 * vit * COLOR.a;
	p.y += max(cos(INSTANCE_CUSTOM.x) * cote, 0.0) * bas * 0.14 * vit * COLOR.a;
	p.y += abs(sin(INSTANCE_CUSTOM.x)) * 0.06 * vit;
	// Le buste penche dans la course, et avec le coup ; l'arme se lève, puis s'abat.
	float haut = smoothstep(0.8, 1.7, p.y);
	p.z += haut * (0.16 * vit + 0.30 * INSTANCE_CUSTOM.z);
	p.y += (1.0 - COLOR.a) * mix(0.38, -0.30, INSTANCE_CUSTOM.z) * (1.0 - vit);
	p.z += (1.0 - COLOR.a) * 0.45 * INSTANCE_CUSTOM.z;
	// Il tombe d'un bloc, en arrière.
	float a = INSTANCE_CUSTOM.w * 1.5;
	p.yz = vec2(p.y * cos(a) + 0.12 * sin(a), p.z * cos(a) - p.y * sin(a));
	NORMAL.yz = vec2(NORMAL.y * cos(a) + NORMAL.z * sin(a), NORMAL.z * cos(a) - NORMAL.y * sin(a));
	VERTEX = p;
	dos = hasard;
	vec3 vers = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	recue = ambiance + feu + lune * max(dot(vers, normalize(lune_ou)), 0.0);
}

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	ALBEDO = COLOR.rgb * clarte * (0.65 + 0.5 * dos) * recue + lisere * bord * 0.45;
}
