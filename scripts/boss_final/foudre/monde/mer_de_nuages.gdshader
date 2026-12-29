// La mer de nuages d'où sortent les pics : une vraie surface, bosselée, qui se creuse et
// s'enroule lentement. Elle est pleine ; seul son contact avec la roche est fondu.
// « densite » : le tonnerre la déchire.
shader_type spatial;
render_mode unshaded, depth_draw_always, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D profondeur : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 sombre : source_color = vec3(0.07, 0.08, 0.11);
uniform vec3 clair : source_color = vec3(0.36, 0.40, 0.47);
uniform vec3 horizon : source_color = vec3(0.17, 0.19, 0.24);
uniform vec3 lueur : source_color = vec3(0.72, 0.80, 1.0);
uniform vec3 vers_jour = vec3(0.3, 0.8, 0.2);
uniform vec4 eclair = vec4(0.0, 0.0, 1.0, 0.0);
uniform float vagues_m = 7.0;
uniform float fin_m = 330.0;
uniform float densite : hint_range(0.0, 1.0) = 1.0;

varying vec3 ici;
varying float haut;

float gonfle(vec2 p) {
	float a = textureLod(bruit, p * 0.0052 + vec2(TIME * 0.0011, 0.0), 0.0).r;
	float b = textureLod(bruit, p * 0.0150 - vec2(0.0, TIME * 0.0021), 1.0).g;
	return (a - 0.5) * 1.6 + (b - 0.5) * 1.1;
}

void vertex() {
	haut = gonfle(VERTEX.xz);
	VERTEX.y += haut * vagues_m;
	ici = VERTEX;
}

void fragment() {
	vec2 p = ici.xz;
	const float PAS = 2.2;
	vec2 pente = vec2(gonfle(p + vec2(PAS, 0.0)) - haut, gonfle(p + vec2(0.0, PAS)) - haut) * vagues_m / PAS;
	// Les petits rouleaux, dans la lumière seulement.
	float c0 = texture(bruit, p * 0.043 + vec2(TIME * 0.004, 0.0)).g;
	float cx = texture(bruit, (p + vec2(1.1, 0.0)) * 0.043 + vec2(TIME * 0.004, 0.0)).g;
	float cz = texture(bruit, (p + vec2(0.0, 1.1)) * 0.043 + vec2(TIME * 0.004, 0.0)).g;
	float fin = texture(bruit, p * 0.13 - vec2(TIME * 0.009, 0.0)).g;
	pente += vec2(cx - c0, cz - c0) * 3.0;
	vec3 n = normalize(vec3(-pente.x, 1.0, -pente.y));
	float jour = clamp(dot(n, normalize(vers_jour)) * 0.62 + 0.38, 0.0, 1.0);
	float relief = clamp(haut * 0.9 + 0.55 + (c0 - 0.5) * 0.6 + (fin - 0.5) * 0.35, 0.0, 1.0);
	vec3 couleur = mix(sombre, clair, jour * jour * relief);
	vec3 la = (MODEL_MATRIX * vec4(ici, 1.0)).xyz;
	vec3 vers = normalize(la - CAMERA_POSITION_WORLD);
	float loin = length(la - CAMERA_POSITION_WORLD);
	float cote = max(dot(normalize(vers.xz), normalize(eclair.xz)), 0.0);
	couleur += lueur * eclair.w * (0.10 + 0.75 * pow(cote, 6.0) * smoothstep(40.0, 200.0, loin)) * relief;
	couleur = mix(couleur, horizon, smoothstep(70.0, fin_m * 0.92, loin) * 0.96);
	ALBEDO = couleur;

	// Contre la roche, il s'effiloche au lieu de la couper net.
	vec4 fond = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, texture(profondeur, SCREEN_UV).r) * 2.0 - 1.0, 1.0);
	float dessous = VERTEX.z - fond.z / fond.w;
	ALPHA = smoothstep(0.0, 5.0, dessous * (0.6 + 0.8 * fin)) * smoothstep(1.0 - densite, 1.12 - densite, relief * 0.9 + 0.1 + step(0.999, densite));
}
