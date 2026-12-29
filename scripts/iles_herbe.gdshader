shader_type spatial;
// L'herbe rousse des îles : la même image que celle de la lande, posée une fois pour toutes. Au-delà
// de « fin » mètres, les touffes rentrent dans le sol, qui prend leur couleur (iles_roche.gdshader).
// Donnée de l'instance : r la touffe choisie, g l'ombre, b le départ du vent.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 teinte = vec3(1.0);
uniform vec3 teinte_sol = vec3(0.1);
uniform float lueur = 0.0;
uniform float fin = 45.0;
uniform float saturation = 1.0;
uniform vec3 verte = vec3(1.0);   // la teinte des touffes encore vertes
varying float vert;
varying float pied;
varying float ton;
void vertex() {
	vec3 monde = MODEL_MATRIX[3].xyz;
	// Les touffes s'éclaircissent avec la distance : chacune a la sienne, entre 40 % de « fin » et « fin ».
	float portee = fin * mix(0.4, 1.0, fract(INSTANCE_CUSTOM.b * 23.7));
	float reste = 1.0 - smoothstep(portee * 0.75, portee, distance(monde, CAMERA_POSITION_WORLD));
	pied = UV.y;
	vert = smoothstep(0.45, 0.75, fract(INSTANCE_CUSTOM.b * 7.31));
	ton = INSTANCE_CUSTOM.g;
	float vague = sin(TIME * 1.3 + monde.x * 0.35 + monde.z * 0.21) * 0.5 + sin(TIME * 2.7 + INSTANCE_CUSTOM.b * 6.283) * 0.2;
	VERTEX.xz += vec2(0.10, 0.06) * vague * (1.0 - UV.y);
	VERTEX.y -= 0.14;                 // la base de l'image, pleine et droite, reste sous terre
	VERTEX *= reste;
	NORMAL = vec3(0.0, 1.0, 0.0);
	UV.x = (floor(INSTANCE_CUSTOM.r * 3.999) + UV.x) * 0.25;
}
void fragment() {
	vec4 c = texture(image, UV);
	if (c.a < 0.36) { discard; }
	vec3 brin = mix(vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), c.rgb, saturation) * mix(teinte, verte, vert);
	ALBEDO = mix(brin * ton, teinte_sol, smoothstep(0.22, 0.80, pied));
	EMISSION = ALBEDO * lueur;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = brin * 0.35 * (1.0 - pied);
	ROUGHNESS = 1.0;
}
