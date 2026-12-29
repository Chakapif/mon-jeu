// Le feu qui traîne derrière un bloc en flammes (choc.gd). Une seule nappe tournée vers la
// caméra, de la tête (UV.y = 0) au bout (1) : du blanc au rouge, puis de la suie. Sans trou
// ni rang de flammes séparées, même quand le bloc va très vite.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 vers = vec3(0.0, 1.0, 0.0);  // de la tête au bout, dans le monde
uniform float longue = 7.0;
uniform float large = 1.9;
uniform float force = 1.0;
uniform float hasard = 0.0;

void vertex() {
	vec3 ici = MODEL_MATRIX[3].xyz;
	vec3 cote = normalize(cross(vers, CAMERA_POSITION_WORLD - ici));
	float le_long = UV.y;
	vec3 ou = ici + vers * (le_long * longue - large * 0.42) + cote * (UV.x - 0.5) * large * 1.5;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ou, 1.0);
}

vec3 chauffe(float t) {
	return vec3(1.0, 0.0, 0.0) * smoothstep(0.02, 0.42, t) + vec3(0.0, 0.46, 0.02) * smoothstep(0.22, 0.85, t)
		+ vec3(0.0, 0.36, 0.34) * smoothstep(0.75, 1.25, t);
}

void fragment() {
	float v = UV.y;
	float x = (UV.x - 0.5) * 2.0;
	float file = TIME * 1.9 + hasard;
	float gros = texture(bruit, vec2(x * 0.16 + hasard, v * 0.42 - file * 0.55)).r;
	float fin = texture(bruit, vec2(x * 0.42 - gros * 0.12, v * 1.25 - file * 1.3)).r;
	float fil = texture(bruit, vec2(x * 0.95 + hasard, v * 0.80 - file * 1.7)).r;
	// Ronde devant, elle s'effile et se déchire en s'éloignant.
	float tete = sqrt(clamp(v * longue / (large * 0.75), 0.0, 1.0));
	float demi = 0.62 * tete * mix(1.0, 0.34, smoothstep(0.05, 1.0, v));
	float ecart = abs(x + (gros - 0.5) * 0.9 * v) / max(demi, 0.02);
	float corps = 1.0 - smoothstep(0.25, 1.15, ecart + (fin - 0.5) * mix(0.35, 1.3, v));
	float dechire = smoothstep(v * 0.95 - 0.35, v * 0.95 + 0.12, fil * 0.65 + fin * 0.45);
	float la = corps * dechire;
	float t = la * (1.35 - 1.30 * pow(v, 0.7)) * mix(0.72, 1.2, fin);
	vec3 feu = chauffe(t) * mix(2.4, 0.9, v) * smoothstep(0.0, 0.12, la);
	float suie = la * smoothstep(0.30, 0.75, v) * (1.0 - smoothstep(0.80, 1.0, v)) * 0.55;
	ALBEDO = (feu * (1.0 - suie * 0.6) + vec3(0.05, 0.045, 0.04) * suie) * force;
	ALPHA = clamp(max(t * 0.75, suie), 0.0, 1.0) * force;
}
