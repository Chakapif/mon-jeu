// Les éclats de dalle arrachés, qui montent en spirale et disparaissent dans le noir.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled, fog_disabled;
#include "spirale.gdshaderinc"

uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 pierre : source_color = vec3(0.3, 0.29, 0.36);

varying float pres;

void vertex() {
	float u = avance(INSTANCE_CUSTOM);
	float a = TIME * mix(3.0, 8.0, INSTANCE_CUSTOM.w) + INSTANCE_CUSTOM.y * 20.0;
	mat3 tourne = mat3(vec3(cos(a), 0.0, sin(a)), vec3(0.0, 1.0, 0.0), vec3(-sin(a), 0.0, cos(a)))
			* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(a * 0.7), -sin(a * 0.7)), vec3(0.0, sin(a * 0.7), cos(a * 0.7)));
	float taille = mix(0.1, 0.42, INSTANCE_CUSTOM.w * INSTANCE_CUSTOM.w) * smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.75, 0.97, u));
	taille *= smoothstep(0.15, 0.6, part) * (1.0 - smoothstep(0.93, 0.98, part));
	vec3 ici = chemin(u, INSTANCE_CUSTOM);
	ici.y += 0.25 + sin(u * PI) * 0.5;
	VERTEX = ici + tourne * VERTEX * vec3(1.0, 0.55, 0.8) * taille;
	pres = u;
}

void fragment() {
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(face, VIEW) < 0.0 ? -face : face;
	ALBEDO = pierre * mix(1.0, 0.35, pres);
	ROUGHNESS = 1.0;
	EMISSION = magie * pow(pres, 4.0) * 0.8;
}
