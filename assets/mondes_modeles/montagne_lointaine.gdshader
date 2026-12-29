shader_type spatial;
render_mode fog_disabled, shadows_disabled, specular_disabled;
// Une montagne plus loin que la fin du brouillard de la carte, qui l'effacerait en entier.
// Elle ne le reçoit donc pas : elle porte sa propre brume, plus épaisse au pied qu'au sommet.
// Trop épaisse au pied, elle prend la couleur du ciel et la montagne a l'air transparente.

uniform sampler2D couleur : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 teinte : source_color = vec3(1.0);
/// Neige sur ce qui est moins raide que cela : 1 = seulement à plat, 0 = partout ; au-dessus de 1, aucune.
uniform float neige_seuil = 2.0;
uniform vec3 neige : source_color = vec3(0.84, 0.88, 0.94);
uniform vec3 brume : source_color = vec3(0.3, 0.33, 0.42);
/// Part de brume au pied, puis au sommet.
uniform float brume_au_pied : hint_range(0.0, 1.0) = 0.5;
uniform float brume_au_sommet : hint_range(0.0, 1.0) = 0.25;
/// Entre ces deux hauteurs du modèle (m), la brume passe de l'une à l'autre.
uniform float pied_m = 60.0;
uniform float sommet_m = 330.0;

varying float hauteur;

void vertex() {
	hauteur = VERTEX.y;
}

void fragment() {
	vec3 grain = vec3(texture(relief, UV).xy * 2.0 - 1.0, 0.0);
	grain.z = sqrt(max(0.0, 1.0 - dot(grain.xy, grain.xy)));  // absent des images de relief compressées
	NORMAL = normalize(TANGENT * grain.x + BINORMAL * grain.y + NORMAL * grain.z);
	float a_plat = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec3 roche = texture(couleur, UV).rgb * teinte;
	vec3 peau = mix(roche, neige, smoothstep(neige_seuil - 0.08, neige_seuil + 0.08, a_plat));
	float part = mix(brume_au_pied, brume_au_sommet, smoothstep(pied_m, sommet_m, hauteur));
	ALBEDO = peau * (1.0 - part);
	ROUGHNESS = 1.0;
	EMISSION = brume * part;
}
