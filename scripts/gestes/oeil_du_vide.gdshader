// L'œil du regard : une déchirure dans le noir, qui s'ouvre. Sur un carré debout de LARGE sur
// HAUT mètres. incantation_regard.gd l'ouvre en étirant son nœud : ici, on défait cet
// étirement, et ce sont les paupières qui s'écartent. Trois profondeurs, donc il a du volume
// quand on se déplace : le bord, l'iris derrière, la pupille au fond.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 fond : source_color = vec3(0.012, 0.006, 0.03);
uniform vec3 feu : source_color = vec3(0.48, 0.16, 0.95);
uniform vec3 vif : source_color = vec3(0.9, 0.78, 1.0);
uniform vec2 demi_oeil_m = vec2(3.5, 1.8);  // grand ouvert, du milieu au coin et à la paupière
uniform float iris_m = 1.45;
uniform float creux_m = 0.9;                // la profondeur de l'iris ; la pupille est deux fois plus loin

varying vec2 ici;      // en mètres, sur le carré
varying float ouvert;  // de 0 à 1
varying vec3 vers_l_oeil;

void vertex() {
	float large = length(MODEL_MATRIX[0].xyz);
	ouvert = clamp(length(MODEL_MATRIX[1].xyz) / large, 0.01, 1.0);
	ici = VERTEX.xy;
	vec3 camera = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	camera.y *= ouvert;  // le repère du nœud est écrasé, pas ce qu'on dessine
	vers_l_oeil = vec3(ici, 0.0) - camera;
	VERTEX.y /= ouvert;
}

// Où tombe le regard sur un plan [recul] mètres derrière le carré.
vec2 plus_loin(float recul) {
	vec3 sens = vers_l_oeil;
	float devant = max(abs(sens.z), 0.35 * length(sens));
	return ici + sens.xy / devant * recul;
}

void fragment() {
	float n = texture(bruit, ici * 0.16 + vec2(TIME * 0.02, -TIME * 0.05)).r;
	float fin = texture(bruit, ici * 0.55 - vec2(0.0, TIME * 0.11)).r;
	// La paupière : une amande, au bord rongé qui bouge un peu.
	float coin = clamp(1.0 - pow(abs(ici.x) / demi_oeil_m.x, 2.0), 0.0, 1.0);
	float paupiere = demi_oeil_m.y * ouvert * pow(coin, 0.8) + (n - 0.5) * 0.35 * coin;
	float dedans = paupiere - abs(ici.y);  // en mètres, positif dans l'œil
	float oeil = smoothstep(-0.02, 0.05, dedans) * step(0.001, coin);

	// Le blanc de l'œil n'est pas blanc : du noir, où des veines claires vont vers l'iris.
	vec2 globe = plus_loin(creux_m * 0.4);
	float angle = atan(globe.y, globe.x);
	float loin = length(globe);
	float veine = texture(bruit, vec2(angle * 0.9, loin * 0.12)).r;
	veine = pow(1.0 - clamp(abs(veine - 0.5) * 9.0, 0.0, 1.0), 2.0);
	vec3 couleur = fond + feu * veine * 0.35 * smoothstep(3.4, 1.2, loin);

	// L'iris : des fibres de feu qui coulent vers la pupille.
	vec2 p = plus_loin(creux_m);
	float r = length(p) / iris_m;
	float a = atan(p.y, p.x);
	float fibres = texture(bruit, vec2(a * 1.6, r * 0.35 + TIME * 0.09)).r;
	float braises = texture(bruit, vec2(a * 4.5 + 0.3, r * 0.9 + TIME * 0.16)).r;
	float iris = 1.0 - smoothstep(0.86, 1.02, r + (fibres - 0.5) * 0.16);
	vec3 flamme = mix(feu * 0.35, feu * 1.5, smoothstep(0.3, 0.7, fibres));
	flamme = mix(flamme, vif * 1.5, smoothstep(0.55, 0.85, braises) * smoothstep(1.0, 0.25, r));
	flamme += vif * smoothstep(0.55, 0.2, r) * 0.6;
	couleur = mix(couleur, flamme, iris);
	couleur += feu * smoothstep(1.7, 1.0, r) * (1.0 - iris) * 0.5;

	// La pupille : une fente, qui se resserre à mesure qu'il s'ouvre.
	vec2 f = plus_loin(creux_m * 2.0) / vec2(mix(0.62, 0.24, ouvert), iris_m * 0.88);
	float fente = 1.0 - smoothstep(0.8, 1.0, length(f) + (fin - 0.5) * 0.18);
	couleur = mix(couleur, vec3(0.0), fente * iris);

	// L'ombre des paupières, puis leur bord en feu : c'est ce qui se voit de loin.
	couleur *= mix(0.25, 1.0, smoothstep(0.0, 0.55, dedans));
	couleur += mix(feu, vif, 0.45) * (1.0 - smoothstep(0.0, 0.13, abs(dedans - 0.03))) * (0.6 + 0.9 * fin) * coin;

	// Dehors, le noir s'échappe en lambeaux, léchés de violet.
	float lambeaux = smoothstep(0.0, 0.55, n * 1.5 - 0.42 + dedans / 1.15) * step(dedans, 0.05);
	lambeaux *= smoothstep(0.0, 0.25, ouvert) * smoothstep(4.4, 3.2, abs(ici.x)) * smoothstep(2.9, 2.2, abs(ici.y));
	vec3 fumee = mix(fond, feu, 0.35 * smoothstep(-0.6, 0.0, dedans) * fin);
	ALBEDO = mix(fumee, couleur, oeil);
	ALPHA = max(oeil, lambeaux * 0.9);
}
