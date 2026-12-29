// La poussière qui file vers le cœur : là où elle passe, le joueur est tiré lui aussi.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "spirale.gdshaderinc"

uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);

varying float force;

void vertex() {
	float u = avance(INSTANCE_CUSTOM);
	vec3 ici = (MODELVIEW_MATRIX * vec4(chemin(u, INSTANCE_CUSTOM), 1.0)).xyz;
	vec3 apres = (MODELVIEW_MATRIX * vec4(chemin(min(u + 0.012 + 0.05 * u, 1.0), INSTANCE_CUSTOM), 1.0)).xyz;
	vec3 long = apres - ici;
	vec3 travers = normalize(cross(long, ici) + vec3(0.0001));
	vec3 place = mix(ici, apres, UV.x) + travers * (UV.y - 0.5) * mix(0.03, 0.075, INSTANCE_CUSTOM.w);
	POSITION = PROJECTION_MATRIX * vec4(place, 1.0);
	force = smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.93, 1.0, u)) * smoothstep(0.02, 0.35, part) * (1.0 - smoothstep(0.93, 0.98, part));
}

void fragment() {
	float bout = UV.x * (1.0 - abs(UV.y * 2.0 - 1.0));
	ALBEDO = mix(magie, vec3(1.0), 0.6) * bout * force * 0.8;
}
