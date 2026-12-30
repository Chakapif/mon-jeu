// L'herbe qui se consume au bord du cercle des météores : une bande brûlée, inégale vers le
// dedans, nette sur le bord exact de la zone, avec la braise qui y couve. Le sol s'éclaire
// comme le terrain : de jour, on voit la brûlure ; de nuit, la braise.
// UV.x : tour (0 à 1) ; UV.y : 0 au-dedans, 1 sur le bord. Le maillage est plat ; « hauteurs »
// dit où est le sol, en 32 points du tour.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, diffuse_lambert, specular_disabled;

const int SONDES = 32;

uniform sampler2D nuages : filter_linear_mipmap, repeat_enable;
uniform float hauteurs[32];
uniform float rayon = 6.0;
uniform float age = 0.0;
uniform float meurt_a = 1000000.0;
uniform vec3 braise : source_color = vec3(1.0, 0.26, 0.04);

varying vec2 metres;
varying vec3 haut;

void vertex() {
	float tour = fract(UV.x) * float(SONDES);
	int i = int(tour) % SONDES;
	vec3 ici = VERTEX + vec3(0.0, mix(hauteurs[i], hauteurs[(i + 1) % SONDES], fract(tour)) + 0.05, 0.0);
	metres = VERTEX.xz;
	VERTEX = (MODELVIEW_MATRIX * vec4(ici, 1.0)).xyz * 0.985;
	haut = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	float d = length(metres);
	float gros = texture(nuages, metres * 0.21).r;
	float fin = texture(nuages, metres * 0.83).r;
	float grain = texture(nuages, metres * 2.9).r;
	float large = mix(0.25, 1.5, smoothstep(0.3, 0.7, gros));    // en mètres, vers le dedans
	float dedans = 1.0 - smoothstep(large * 0.35, large, rayon - d + (fin - 0.5) * 0.5);
	dedans *= 1.0 - smoothstep(rayon - 0.05, rayon, d);
	float brule = dedans * smoothstep(0.22, 0.6, 0.55 * fin + 0.45 * grain + 0.25 * dedans);
	float vit = smoothstep(0.0, 0.5, age) * (1.0 - smoothstep(0.0, 0.6, age - meurt_a));
	// La braise couve par taches, qui s'avivent et s'éteignent au vent.
	float souffle = 0.6 + 0.4 * sin(age * 2.3 + gros * 30.0);
	float veine = pow(1.0 - abs(grain * 2.0 - 1.0), 5.0) * smoothstep(0.35, 0.65, fin);
	// Le lisere du bord couve par morceaux, plus ou moins loin du bord : jamais un trait tiré au compas.
	float lisere = exp(-abs(rayon - d - 0.06 - 0.22 * fin * gros) * mix(9.0, 22.0, grain))
			* smoothstep(0.38, 0.72, fin + 0.35 * (gros - 0.5)) * smoothstep(0.25, 0.6, grain);
	float ardent = dedans * vit * (veine * souffle + 0.8 * lisere);
	NORMAL = haut;
	ALBEDO = vec3(0.016, 0.013, 0.011);
	EMISSION = braise * ardent * 2.0;
	ALPHA = clamp(max(brule * 0.88 * smoothstep(0.0, 0.5, age) * (1.0 - smoothstep(0.2, 1.0, age - meurt_a)), ardent), 0.0, 1.0);
}
