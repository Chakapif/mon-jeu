// Étincelles : chacune part, freine, retombe, et s'étire dans le sens de sa course,
// comme sur une photo. Tout se calcule ici, rien pour le processeur.
// Une instance par étincelle : l'axe X est sa vitesse de départ (m/s) ;
// INSTANCE_CUSTOM : durée de vie (s), largeur (m), tirage, retard (s).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform float age = 0.0;
uniform float gravite = 9.0;
uniform float frein = 4.0;
uniform float pose_s = 0.03;   // temps de pose : plus il est long, plus elle s'étire
uniform float sol = -1000.0;   // hauteur du sol, où elle rebondit
uniform float force = 1.0;
uniform vec3 couleur : source_color = vec3(1.0, 0.62, 0.25);
uniform vec3 fin : source_color = vec3(0.55, 0.12, 0.03);

varying float k;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.w, 0.0);
	k = clamp(t / INSTANCE_CUSTOM.x, 0.0, 1.0);
	float reste = exp(-frein * t);
	vec3 v = MODEL_MATRIX[0].xyz * reste + vec3(0.0, -gravite * t, 0.0);
	vec3 p = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * (1.0 - reste) / frein;
	p.y -= 0.5 * gravite * t * t;
	if (p.y < sol) {
		p.y = sol + (sol - p.y) * 0.35;
		v.y = abs(v.y) * 0.35;
	}
	vec3 vers = CAMERA_POSITION_WORLD - p;
	vec3 cote = normalize(cross(v, vers) + vec3(0.00001));
	// De loin, jamais plus fine qu'un pixel : elle clignoterait.
	float large = max(INSTANCE_CUSTOM.y * (1.0 - 0.6 * k), length(vers) * 0.0016);
	float la = step(0.00001, t) * step(k, 0.999);
	p += (cote * VERTEX.x * large - v * pose_s * (0.5 - VERTEX.y)) * la;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	float travers = 1.0 - abs(UV.x * 2.0 - 1.0);
	float a = travers * sqrt(travers) * pow(1.0 - UV.y, 1.6) * (1.0 - k * k);
	vec3 teinte = mix(mix(vec3(1.0, 0.95, 0.85), couleur, smoothstep(0.0, 0.35, k + UV.y * 0.4)), fin, smoothstep(0.45, 1.0, k));
	ALBEDO = teinte * a * force;
	ALPHA = clamp(a * 0.35, 0.0, 1.0);
}
