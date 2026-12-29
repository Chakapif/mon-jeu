// Une grosse goutte d'acide qui pend, puis tombe : ronde en bas, étirée en haut, elle
// tremble. Le maillage est une boule de rayon 1.
shader_type spatial;
render_mode shadows_disabled, diffuse_lambert;
#include "coup_matieres.gdshaderinc"

varying float haut;

void vertex() {
	float y = VERTEX.y;
	haut = y;
	float serre = y > 0.0 ? pow(1.0 - y, 0.75) * (1.0 - 0.25 * y) : 1.0;
	float tremble = textureLod(bruit, VERTEX.xy * 0.13 + vec2(TIME * 0.35, VERTEX.z * 0.2), 0.0).r - 0.5;
	float large = y > 0.0 ? serre / max(sqrt(1.0 - y * y), 0.05) : 1.0;
	VERTEX = vec3(VERTEX.x * min(large, 1.0), y > 0.0 ? y * 2.7 : y * 0.95, VERTEX.z * min(large, 1.0)) * (1.0 + 0.35 * tremble);
	NORMAL = normalize(vec3(NORMAL.x, NORMAL.y * (y > 0.0 ? 0.35 : 1.0), NORMAL.z) + tremble * 0.8);
}

void fragment() {
	if (trop_pres(FRAGCOORD.xy, length(VERTEX))) {
		discard;
	}
	float n = texture(bruit, UV * vec2(1.0, 0.5) + vec2(0.0, -TIME * 0.12)).r;
	float ecume = smoothstep(0.62, 0.85, n) * 0.5;
	float mince = clamp(pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6) + 0.5 * smoothstep(0.2, 1.0, haut), 0.0, 1.0);
	ALBEDO = acide_mat(ecume);
	EMISSION = acide_luit(ecume, mince) * 1.3;
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
}
