// Les mottes de sable, ou les gouttes d'acide, qu'un coup projette : lancées, étirées par leur
// vitesse, elles retombent. Une instance par grain, posée d'où elle part ; INSTANCE_CUSTOM :
// trois tirages, puis la taille en mètres.
shader_type spatial;
render_mode shadows_disabled, diffuse_lambert;
#include "coup_matieres.gdshaderinc"

const float POIDS = 13.0;

uniform float rayon = 4.5;
uniform float haut_m = 5.0;
uniform float age = 0.0;

varying float pale;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.x * 0.08, 0.0);
	vec3 depart = MODEL_MATRIX[3].xyz - NODE_POSITION_WORLD;
	vec3 dehors = normalize(vec3(depart.x, 0.0, depart.z) + vec3(0.001, 0.0, 0.0));
	float lance = sqrt(2.0 * POIDS * haut_m) * mix(0.35, 1.15, INSTANCE_CUSTOM.y);
	float vol_s = 2.0 * lance / POIDS;
	vec3 vite = dehors * (rayon - length(depart.xz)) * mix(0.3, 1.0, INSTANCE_CUSTOM.z) / vol_s + vec3(0.0, lance - POIDS * t, 0.0);
	vec3 ici = MODEL_MATRIX[3].xyz + dehors * (rayon - length(depart.xz)) * mix(0.3, 1.0, INSTANCE_CUSTOM.z) * t / vol_s
			+ vec3(0.0, lance * t - 0.5 * POIDS * t * t, 0.0);
	float taille = INSTANCE_CUSTOM.w * step(0.0001, t) * (1.0 - smoothstep(0.85, 1.0, t / vol_s));
	taille *= smoothstep(1.5, 4.0, distance(CAMERA_POSITION_WORLD, ici));
	vec3 axe = normalize(vite + vec3(0.0, 0.001, 0.0));
	vec3 travers = normalize(cross(axe, vec3(0.37, 0.12, 0.92)));
	mat3 tourne = mat3(travers, axe, cross(travers, axe));
	float etire = 1.0 + length(vite) * (sorte == 1 ? 0.22 : 0.10);
	pale = INSTANCE_CUSTOM.y;
	NORMAL = tourne * NORMAL;
	VERTEX = tourne * (VERTEX * vec3(1.0, etire, 1.0)) * taille;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(ici, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

void fragment() {
	if (sorte == 0) {
		ALBEDO = teinte * mix(0.55, 1.1, pale);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		float mince = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		ALBEDO = acide_mat(0.25 * pale);
		EMISSION = acide_luit(0.25 * pale, mince);
		ROUGHNESS = 0.1;
		SPECULAR = 0.6;
	}
}
