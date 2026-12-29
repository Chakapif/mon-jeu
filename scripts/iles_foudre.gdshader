shader_type spatial;
// Les arcs de la barrière de foudre (foudre_realiste.gd). Chaque arc est une bande droite que le
// calcul brise à chaque battement : un cœur blanc, un halo froid. NORMAL : la direction de l'arc.
// UV.x : en travers (-1 à 1) ; UV.y : le rang du point ; UV2 : numéro de l'arc, nombre de points.
// r des points : épaisseur du halo (m), g : ampleur des zigzags (m), b : part du temps où il brûle.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 coeur = vec3(0.92, 0.96, 1.0);
uniform vec3 halo = vec3(0.32, 0.5, 0.95);
uniform float force = 1.0;
uniform float battement = 13.0; // changements de forme par seconde
varying float vie;
float alea(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	float temps = TIME * battement + UV2.x * 3.7;
	float pas = floor(temps);
	float rang = UV.y * UV2.y;
	float grand = UV2.y / 5.0;
	vec2 cle = vec2(UV2.x * 17.0 + pas, rang);
	vec3 brise = vec3(alea(cle), alea(cle + 41.3), alea(cle + 87.1)) - 0.5;
	// de grands coudes, puis de petits
	vec2 large = vec2(UV2.x * 17.0 + pas, floor(rang / grand) + 200.0);
	vec3 coude = mix(vec3(alea(large), alea(large + 13.0), alea(large + 29.0)),
			vec3(alea(large + vec2(0.0, 1.0)), alea(large + vec2(13.0, 14.0)), alea(large + vec2(29.0, 30.0))), fract(rang / grand)) - 0.5;
	float tient = sin(clamp(UV.y, 0.0, 1.0) * PI);
	vec3 ecart = (coude * 1.5 + brise * 0.42) * COLOR.g * sqrt(max(tient, 0.0));
	ecart -= NORMAL * dot(ecart, NORMAL) * 0.6;
	ecart.z *= 0.35;
	vec4 vue = MODELVIEW_MATRIX * vec4(VERTEX + ecart, 1.0);
	vec3 axe = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 cote = normalize(cross(axe, normalize(vue.xyz)));
	// De loin, un arc ne devient jamais plus fin qu'un trait bien visible.
	vue.xyz += cote * UV.x * max(COLOR.r, length(vue.xyz) * 0.0035);
	float allume = step(alea(vec2(UV2.x + 5.0, pas)), COLOR.b);
	vie = allume * (1.0 - fract(temps) * 0.55) + (1.0 - allume) * 0.06;
	POSITION = PROJECTION_MATRIX * vue;
}
void fragment() {
	float x = abs(UV.x);
	float c = smoothstep(0.16, 0.05, x);
	float h = pow(max(1.0 - x, 0.0), 2.6);
	ALBEDO = (coeur * c * 1.6 + halo * h * 0.75) * vie * force;
	ALPHA = 1.0;
}
