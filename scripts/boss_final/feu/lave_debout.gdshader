// La vague de lave : une croûte noire qui casse sur de la roche fondue, plus haute au front,
// qui remonte et bave par-dessus la crête. UV.x : le long, en mètres ; UV.y : du dos (0) à
// la crête (0,55) puis au pied du front (1).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 chaud : source_color = vec3(1.0, 0.36, 0.05);
uniform vec3 vif : source_color = vec3(1.0, 0.85, 0.45);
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
	// La croûte monte le long du front et casse à la crête.
	vec2 p = vec2(lu.x * 0.22, lu.y * 0.9 + TIME * 0.28);
	float n = texture(bruit, p).r;
	float m = texture(bruit, p * 2.7 + 0.4).r;
	float fil = abs(n - 0.5) + 0.4 * abs(m - 0.5);
	float crete = exp(-abs(lu.y - 0.58) * 9.0);
	float pied = smoothstep(0.75, 1.0, lu.y);
	float ouvre = 0.05 + 0.22 * crete + 0.16 * pied;
	float fente = 1.0 - smoothstep(ouvre, ouvre + 0.05, fil);
	float halo = exp(-max(fil - ouvre, 0.0) * 14.0);
	ALBEDO = vec3(0.035, 0.028, 0.026) * (0.5 + m) * (1.0 - fente);
	ROUGHNESS = 0.55 + 0.35 * m;
	vec3 lave = mix(chaud, vif, smoothstep(0.35, 0.9, fente * (0.35 + crete * 0.6 + 0.4 * m)));
	EMISSION = lave * fente + chaud * halo * 0.22;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(n - 0.5, 0.0, m - 0.5, 0.0)).xyz * 0.9);
}
