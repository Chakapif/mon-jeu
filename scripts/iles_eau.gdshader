shader_type spatial;
// Les cascades des îles (cascades_realistes.gd) : une nappe qui se déchire en filets, puis en embruns.
// UV.x : en travers (0 à 1). UV.y : le temps que l'eau a mis pour venir là, en secondes : elle accélère
// comme une vraie chute. UV2.x : 0 dans le ruisseau, puis de 0 à 1 le long de la chute. UV2.y : largeur
// en mètres. Rouge des points : départ propre à la nappe ; vert : sa force.
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform sampler2D filets : filter_linear_mipmap, repeat_enable;
uniform float niveau = -0.6;
uniform vec3 eau = vec3(0.06, 0.085, 0.09);
uniform vec3 blanche = vec3(0.62, 0.66, 0.68);
uniform vec3 ciel = vec3(0.16, 0.20, 0.27); // ce que l'eau calme renvoie, vue de biais
uniform float lueur = 0.0;
varying float hauteur;
void vertex() {
	hauteur = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - niveau;
}
void fragment() {
	if (hauteur < 0.0) { discard; }
	float chute = UV2.x, temps = UV.y - TIME;
	float x = UV.x * UV2.y * 0.2 + COLOR.r * 3.7;
	vec3 a = texture(filets, vec2(x, temps * 0.62)).rgb;
	vec3 b = texture(filets, vec2(x * 1.6 + 0.37, temps * 0.95 + 0.2)).rgb;
	float corps = a.r * 0.6 + b.r * 0.4;
	float bord = min(UV.x, 1.0 - UV.x) + (a.r - 0.5) * 0.16;
	float tombe = smoothstep(0.0, 0.03, chute);
	// La nappe tient au bord, se fend, puis il n'en reste que des filets.
	float seuil = mix(0.16, 0.62, smoothstep(0.0, 0.85, chute));
	float nappe = smoothstep(seuil, seuil + 0.26, corps) * mix(1.0, 0.45, smoothstep(0.5, 1.0, chute));
	float embruns = b.g * smoothstep(0.12, 0.5, chute) * 0.75 + a.b * smoothstep(0.35, 0.8, chute) * 0.22;
	float blanc = mix(smoothstep(0.6, 1.0, corps) * 0.16, 0.35 + 0.65 * corps, tombe);
	ALBEDO = mix(eau, blanche, blanc);
	float biais = pow(1.0 - clamp(dot(normalize(VIEW), normalize((VIEW_MATRIX * vec4((a.r - 0.5) * 0.35, 1.0, (b.r - 0.5) * 0.35, 0.0)).xyz)), 0.0, 1.0), 2.5);
	EMISSION = ALBEDO * lueur + ciel * biais * (1.0 - tombe);
	ALPHA = mix(0.86, max(nappe * 0.9, embruns), tombe) * COLOR.g
			* smoothstep(0.0, 0.10 + 0.22 * chute, bord) * smoothstep(0.0, 1.6, hauteur + 0.4);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
