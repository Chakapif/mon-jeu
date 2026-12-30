shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Un étal qui a brûlé : du charbon craquelé, des trous dans ce qui était en haut (la toile,
// l'auvent), et des braises dans les fentes tant que « braise » n'est pas retombée à 0.

uniform float braise : hint_range(0.0, 1.0) = 0.0;
uniform float troue_des_m = 1.7;  // au-dessus du sol de l'étal
uniform float troue_part : hint_range(0.0, 1.0) = 0.42;
uniform vec3 pied = vec3(0.0);    // le sol sous l'étal
varying vec3 ici;

float alea(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float bruit(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(alea(i), alea(i + vec3(1, 0, 0)), f.x), mix(alea(i + vec3(0, 1, 0)), alea(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(alea(i + vec3(0, 0, 1)), alea(i + vec3(1, 0, 1)), f.x), mix(alea(i + vec3(0, 1, 1)), alea(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() { ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - pied; }

void fragment() {
	float gros = bruit(ici * 2.1) * 0.7 + bruit(ici * 6.3) * 0.3;
	float haut = smoothstep(troue_des_m - 0.3, troue_des_m + 0.2, ici.y);
	float bord = gros - (1.0 - troue_part * haut);
	if (bord > 0.0) { discard; }
	float grain = bruit(ici * 17.0);
	float fente = 1.0 - smoothstep(0.0, 0.07, abs(bruit(ici * 8.0) - 0.5));
	ALBEDO = mix(vec3(0.010, 0.009, 0.008), vec3(0.055, 0.050, 0.046), grain) * (1.0 - 0.7 * fente);
	ROUGHNESS = 1.0;
	float lisere = smoothstep(-0.05, 0.0, bord) * haut;
	EMISSION = vec3(1.0, 0.27, 0.05) * (fente * 0.8 + lisere * 1.6) * braise * (0.7 + 0.3 * sin(TIME * 2.3 + gros * 20.0));
}
