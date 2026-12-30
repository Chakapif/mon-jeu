// Le corps du Tisseombre pendant la forme : posé par-dessus ses matières
// (material_overlay), il les mange par lambeaux, des mains et des pieds vers le cœur.
// Éclairé comme le reste : sans lumière, ce serait un aplat de peinture. Des veines y
// luisent de plus en plus : le danger se lit sur lui.
shader_type spatial;
render_mode depth_draw_never, shadows_disabled;

uniform vec3 coeur : source_color = vec3(0.11, 0.04, 0.09);
uniform vec3 bord : source_color = vec3(0.86, 0.71, 0.80);
uniform float force = 0.0;   // 0 : son corps ; 1 : presque plus que de l'ombre
uniform vec3 veine_pale : source_color = vec3(0.48, 0.18, 0.55);
uniform float veines = 0.0;  // suit la puissance : 0, à peine visibles ; 1, nettes et battantes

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
	// Juste au-dessus de la peau : à la même place, les deux se mélangent en pointillés.
	VERTEX += NORMAL * 0.005;
}

void fragment() {
	vec3 ou = ici * vec3(7.0, 4.0, 7.0) - vec3(0.0, TIME * 0.9, 0.0);
	float grain = bruit(ou) * 0.6 + bruit(ou * 2.7) * 0.28 + bruit(ou * 6.1) * 0.12;
	// Les bouts d'abord : loin de l'axe du corps, ou près du sol.
	float bout = clamp(smoothstep(0.16, 0.5, length(ici.xz)) + smoothstep(0.7, 0.05, ici.y), 0.0, 1.0);
	float contour = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float mange = force * (0.55 + 0.75 * bout) + contour * 0.25 * force - grain * 0.85;
	float plein = smoothstep(0.0, 0.3, mange);
	float lisere = smoothstep(0.0, 0.05, mange) * (1.0 - smoothstep(0.05, 0.14, mange));
	ALBEDO = mix(coeur * 0.35, bord * 0.5, lisere * 0.5);
	// Un trait fin, de même épaisseur partout : sans la pente du bruit, il s'étalerait en taches.
	vec3 tordu = ici * vec3(9.0, 4.0, 9.0) + vec3(bruit(ici * 7.0), bruit(ici * 7.0 + 5.0), bruit(ici * 7.0 + 9.0)) * 2.2;
	float relief = bruit(tordu) * 0.7 + bruit(tordu * 2.3 + 4.0) * 0.3;
	float veine = 1.0 - smoothstep(0.2, 1.0, abs(relief - 0.5) / (fwidth(relief) * 0.8 + 0.004));
	// Un cœur qui cogne : un coup bref, puis rien ; presque immobile tant qu'elles dorment.
	float coup = pow(0.5 + 0.5 * sin(TIME * 7.5 - ici.y * 3.0), 3.0);
	float bat = mix(0.8, 0.45 + coup, veines);
	EMISSION = veine_pale * veine * smoothstep(0.0, 0.12, mange) * bat * mix(0.03, 0.62, veines);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	ALPHA = clamp(plein * 0.93 + lisere * 0.25, 0.0, 0.95);
}
