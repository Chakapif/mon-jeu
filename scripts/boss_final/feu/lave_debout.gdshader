// La vague de lave : une croûte noire qui casse sur de la roche fondue, plus haute au front,
// qui remonte et bave par-dessus la crête. UV.x : le long, en mètres ; UV.y : du dos (0) à
// la crête (0,55) puis au pied du front (1).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;
#include "incandescent.gdshaderinc"

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform float monte = 1.0;  // de 0 à 1 : elle sort du lac pendant l'annonce

varying vec2 lu;

void vertex() {
	lu = UV;
	float houle = textureLod(bruit, vec2(UV.x * 0.045 + TIME * 0.07, 0.3), 1.0).r;
	float bosse = textureLod(bruit, vec2(UV.x * 0.16, UV.y * 0.3 - TIME * 0.25), 1.0).b - 0.5;
	VERTEX.y *= monte * mix(0.8, 1.08, houle);
	VERTEX += NORMAL * bosse * 0.35 * smoothstep(0.0, 0.2, VERTEX.y);
}

void fragment() {
	// La croûte monte le long du front et casse à la crête. Trois tailles de plaques : les
	// grandes dérivent, les petites se fendent dedans.
	vec2 p = vec2(lu.x * 0.16, lu.y * 0.7 + TIME * 0.24);
	float n = texture(bruit, p).r;
	vec2 tord = p + (n - 0.5) * 0.25;
	float grand = texture(bruit, tord * 1.6 + 0.4).b;
	float petit = texture(bruit, tord * 4.3 + 0.1).b;
	float grain = texture(bruit, p * 9.0).r;
	float crete = exp(-abs(lu.y - 0.58) * 7.0);
	float pied = smoothstep(0.72, 1.0, lu.y);
	// Plus ça casse, plus c'est chaud : la crête et le pied sont presque nus.
	float chaud = pow(clamp(grand * 1.1, 0.0, 1.0), mix(6.0, 1.6, max(crete, pied)))
		+ 0.45 * pow(clamp(petit * 1.05, 0.0, 1.0), mix(9.0, 3.5, crete)) * smoothstep(0.35, 0.7, n);
	chaud = clamp(chaud * (0.72 + 0.45 * crete + 0.3 * pied) + (grain - 0.5) * 0.14, 0.0, 1.0);
	float croute = 1.0 - smoothstep(0.12, 0.45, chaud);
	ALBEDO = vec3(0.036, 0.030, 0.028) * (0.35 + 1.2 * grain) * croute;
	ROUGHNESS = mix(0.35, 0.95, croute);
	EMISSION = incandescent(chaud);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(n - 0.5, grain - 0.5, grand - 0.5, 0.0)).xyz * 1.1 * croute);
}
