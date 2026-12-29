shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// De vraies falaises relevées, avec leurs images : les parois du cratère, éclairées d'en bas
// par la lave, et les flancs des îlots du ciel. Couleur des sommets : rouge = ombre des creux.

uniform sampler2D roche : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D roche_relief : hint_normal, filter_linear_mipmap;
uniform vec3 teinte = vec3(1.0);
uniform vec3 lueur : source_color = vec3(0.0);
// Hauteurs comptées depuis le centre du combat, lui-même à « centre_y » dans le monde.
uniform float centre_y = 0.0;
uniform float lueur_y = -14.0;
uniform float lueur_m = 30.0;

varying vec3 monde;
varying vec3 normale;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(normale);
	// Le modèle n'a pas de tangentes : la base de l'image se tire de ce que l'écran voit.
	vec3 dx = dFdx(monde);
	vec3 dy = dFdy(monde);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	float sens = ux.x * uy.y - uy.x * ux.y;
	vec3 t = (dx * uy.y - dy * ux.y) * (sens < 0.0 ? -1.0 : 1.0);
	t = normalize(t - n * dot(n, t) + vec3(1e-6, 0.0, 0.0));
	vec2 r = texture(roche_relief, UV).xy * 2.0 - 1.0;
	n = normalize(n * sqrt(max(1.0 - dot(r, r), 0.05)) + t * r.x + cross(n, t) * r.y);
	vec3 c = texture(roche, UV).rgb * teinte;
	float creux = COLOR.r;
	float bas = 1.0 - smoothstep(lueur_y, lueur_y + lueur_m, monde.y - centre_y);
	// Ce qui regarde vers le bas prend la lueur ; les creux restent noirs.
	float face = clamp(0.45 - n.y * 0.75, 0.0, 1.0);
	ALBEDO = c * creux * creux;
	EMISSION = lueur * (0.06 + c * 3.2) * bas * bas * face * creux;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
