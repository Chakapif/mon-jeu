// Le corps du Tisseombre pendant la forme : posé par-dessus ses matières
// (material_overlay), il les mange par lambeaux, surtout par les bords.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

uniform vec3 coeur : source_color = vec3(0.11, 0.04, 0.09);
uniform vec3 bord : source_color = vec3(0.86, 0.71, 0.80);
uniform float force = 0.0;   // 0 : son corps ; 1 : presque plus que de l'ombre

varying vec3 ici;

float hasard(vec3 p) {
	return fract(sin(dot(p, vec3(41.3, 289.1, 97.7))) * 43758.5453);
}

float bruit(vec3 p) {
	vec3 i = floor(p);
	vec3 f = smoothstep(0.0, 1.0, fract(p));
	float bas = mix(mix(hasard(i), hasard(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hasard(i + vec3(0.0, 1.0, 0.0)), hasard(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float haut = mix(mix(hasard(i + vec3(0.0, 0.0, 1.0)), hasard(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hasard(i + vec3(0.0, 1.0, 1.0)), hasard(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(bas, haut, f.z);
}

void vertex() {
	// Dans le repère du héros : les lambeaux le suivent quand il court.
	ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
}

void fragment() {
	float grain = bruit(ici * vec3(9.0, 5.0, 9.0) - vec3(0.0, TIME * 1.3, 0.0));
	float contour = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float mange = clamp(force * 1.15 - grain + contour * 0.35 * force, 0.0, 1.0);
	float plein = smoothstep(0.02, 0.22, mange);
	float lisere = plein * (1.0 - smoothstep(0.1, 0.3, mange));
	ALBEDO = mix(coeur, bord, lisere * 0.55);
	ALPHA = plein * 0.92;
}
