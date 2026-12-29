// L'onde du cœur : la chair du sol se lève en vague, et l'or brûle sur sa crête. Le maillage
// est une bande enroulée : UV.x fait le tour, UV.y monte de 0 (le pied, derrière) à 1 (la
// crête) puis à 2 (le pied, devant). Le même code dessine la lueur au-dessus (« voile »).
shader_type spatial;
render_mode cull_disabled, shadows_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 lisere : source_color = vec3(1.0, 0.7, 0.2);
uniform vec3 lisere_vif : source_color = vec3(1.0, 0.94, 0.8);
uniform vec3 chair : source_color = vec3(0.23, 0.07, 0.05);
uniform float front = 2.0;       // mètres du cœur à la crête
uniform float haut_m = 1.9;
uniform float large_m = 2.6;
uniform float pres_m = 2.5;      // plus près de la caméra, elle s'efface
uniform float loin_m = 8.0;

varying vec2 lu;
varying float grain;

void vertex() {
	float a = UV.x * TAU;
	vec2 sens = vec2(cos(a), sin(a));
	lu = UV;
	grain = textureLod(bruit, vec2(UV.x * 9.0, front * 0.05), 0.0).r;
	float monte = UV.y <= 1.0 ? smoothstep(0.0, 1.0, UV.y) : 1.0 - smoothstep(0.15, 1.0, UV.y - 1.0);
	// La face de devant est raide et se creuse, comme une lame qui va casser.
	float recul = UV.y <= 1.0 ? (UV.y - 1.0) * large_m : sin((UV.y - 1.0) * PI) * -0.35 + (UV.y - 1.0) * 0.25;
	float r = max(front + recul + (grain - 0.5) * 0.5, 0.05);
	VERTEX = vec3(sens.x * r, monte * haut_m * (0.75 + 0.5 * grain), sens.y * r);
	NORMAL = normalize(vec3(sens.x * (UV.y > 1.0 ? 1.0 : -0.6), 0.6, sens.y * (UV.y > 1.0 ? 1.0 : -0.6)));
}

void fragment() {
	float n = texture(bruit, vec2(lu.x * 40.0, lu.y * 0.6 - TIME * 0.4)).r;
	float crete = exp(-abs(lu.y - 1.0) * 5.0);
	float veine = smoothstep(0.6, 0.78, texture(bruit, vec2(lu.x * 14.0, lu.y * 0.35 + TIME * 0.2)).r);
	ALBEDO = chair * (0.6 + 0.8 * n);
	ROUGHNESS = 0.32;
	EMISSION = mix(lisere, lisere_vif, crete * crete) * (2.2 * crete * (0.5 + n) + 0.5 * veine * smoothstep(0.2, 1.0, lu.y));
	float cache = smoothstep(pres_m, loin_m, length(VERTEX));
	if (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) > cache) {
		discard;
	}
}
