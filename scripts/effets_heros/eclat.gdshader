// La lueur du métal au point touché : petite, couchée dans le sens du coup, aux bords
// mangés. Ni rayons ni étoile. Un dixième de seconde.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float age = 0.0;
uniform float duree_s = 0.1;
uniform float taille = 0.5;
uniform float allonge = 2.5;   // 1 : ronde ; plus : étirée dans le sens du coup
uniform float force = 0.6;
uniform float alea = 0.0;
uniform vec3 sens = vec3(1.0, 0.0, 0.0);
uniform vec3 couleur : source_color = vec3(1.0, 0.75, 0.45);

void vertex() {
	vec3 ici = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec2 x = (VIEW_MATRIX * vec4(sens, 0.0)).xy;
	x = length(x) < 0.05 ? vec2(1.0, 0.0) : normalize(x);
	VERTEX = ici + vec3(x * VERTEX.x + vec2(-x.y, x.x) * VERTEX.y, 0.0) * taille;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 q = vec2(p.x, p.y * allonge);
	float k = clamp(age / duree_s, 0.0, 1.0);
	float grain = texture(bruit, UV * 0.9 + alea).r;
	float r = length(q) + (grain - 0.5) * 0.7;
	float coeur = exp(-r * r * mix(10.0, 26.0, k)) * (1.0 - smoothstep(0.7, 1.0, length(p)));
	float fin = (1.0 - k) * (1.0 - k);
	ALBEDO = mix(couleur, vec3(1.0, 0.95, 0.88), coeur * coeur) * coeur * fin * force;
	ALPHA = clamp(coeur * fin * force * 0.4, 0.0, 1.0);
}
