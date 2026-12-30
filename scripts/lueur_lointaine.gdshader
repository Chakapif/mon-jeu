shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Une lueur de feu au ras de l'horizon, tournée vers la caméra autour de la verticale. Son
// haut ondule comme une fumée éclairée d'en dessous, et elle s'éteint d'elle-même sur ses
// bords et contre ce qu'elle touche, sol ou mur : aucune arête ne se voit.

uniform vec3 teinte : source_color = vec3(1.0, 0.36, 0.08);
uniform vec3 coeur : source_color = vec3(1.0, 0.62, 0.26);  // au ras du sol, là où sont les feux
uniform float force = 0.0;
uniform sampler2D fond : hint_depth_texture, filter_nearest, repeat_disable;

void vertex() {
	vec3 vers = normalize(vec3(CAMERA_POSITION_WORLD.x - NODE_POSITION_WORLD.x, 0.0, CAMERA_POSITION_WORLD.z - NODE_POSITION_WORLD.z) + vec3(0.0001, 0.0, 0.0));
	vec3 droite = normalize(cross(vec3(0.0, 1.0, 0.0), vers));
	vec3 ici = NODE_POSITION_WORLD + droite * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(ici, 1.0)).xyz;
}

float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float bruit(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(alea(i), alea(i + vec2(1.0, 0.0)), f.x), mix(alea(i + vec2(0.0, 1.0)), alea(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float haut = 1.0 - UV.y;
	float large = 1.0 - smoothstep(0.1, 1.0, abs(UV.x - 0.5) * 2.0);
	vec2 p = vec2(UV.x * 9.0, haut * 2.2 - TIME * 0.09);
	float n = bruit(p) * 0.65 + bruit(p * 2.7 + 4.1) * 0.35;
	float sommet = mix(0.4, 1.0, n) * mix(0.55, 1.0, large);
	float monte = 1.0 - smoothstep(0.1, max(sommet, 0.2), haut);
	float pied = smoothstep(0.0, 0.24, haut);
	float bat = 0.9 + 0.1 * bruit(vec2(UV.x * 6.0, TIME * 1.3));
	float z = texture(fond, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0;
#endif
	vec4 derriere = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float vide = smoothstep(0.0, 14.0, VERTEX.z - derriere.z / derriere.w);
	ALBEDO = mix(teinte, coeur, monte * monte * 0.35);
	ALPHA = large * large * monte * monte * pied * vide * force * bat * 0.85;
}
