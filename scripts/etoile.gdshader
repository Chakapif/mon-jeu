shader_type spatial;
// La lumière d'une étoile qui tombe (etoile_vue.gd) : une bande tendue entre deux points du
// monde et tournée vers la caméra, ou un éclat rond si les deux points se confondent.
// Une addition de lumière : ni ombre, ni reflet, ni profondeur écrite.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform vec3 tete;                 // dans le monde
uniform vec3 queue;
uniform float largeur = 4.0;
uniform float taille_min = 0.0;    // part de la distance : de loin, elle ne devient jamais un point perdu
uniform float force = 1.0;
uniform bool rond = false;
uniform vec3 couleur : source_color = vec3(0.45, 0.68, 1.0);
uniform sampler2D bruit : repeat_enable;

void vertex() {
	vec3 a = (VIEW_MATRIX * vec4(tete, 1.0)).xyz;
	float large = max(largeur, length(a) * taille_min);
	if (rond) {
		VERTEX = a + vec3((UV - 0.5) * large, 0.0);
	} else {
		vec3 b = (VIEW_MATRIX * vec4(queue, 1.0)).xyz;
		vec3 ici = mix(a, b, UV.y);
		vec3 travers = cross(b - a, ici);
		travers = length(travers) > 0.001 ? normalize(travers) : vec3(1.0, 0.0, 0.0);
		VERTEX = ici + travers * (UV.x - 0.5) * large;
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float lueur;
	float coeur;
	if (rond) {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		coeur = exp(-r * r * 40.0);
		// Deux traits fins, comme dans un œil ébloui, et un halo qui meurt avant le bord.
		float traits = exp(-abs(p.x) * 26.0) * exp(-abs(p.y) * 3.5) + exp(-abs(p.y) * 26.0) * exp(-abs(p.x) * 3.5);
		lueur = coeur + (exp(-r * 5.0) * 0.5 + traits * 0.35) * smoothstep(1.0, 0.55, r);
	} else {
		float t = (UV.x - 0.5) * 2.0;
		float grain = texture(bruit, vec2(UV.x * 0.35, UV.y * 1.7 - TIME * 0.25)).r;
		coeur = exp(-t * t * 70.0);
		lueur = coeur + exp(-t * t * 9.0) * 0.3 * (0.45 + grain) * smoothstep(1.0, 0.6, abs(t));
		lueur *= pow(1.0 - UV.y, 1.7);
	}
	ALBEDO = mix(couleur, vec3(1.0), clamp(coeur, 0.0, 1.0) * 0.8) * lueur * force;
}
