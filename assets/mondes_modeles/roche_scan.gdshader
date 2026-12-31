shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Une roche scannée (image dépliée), plus deux choses que le scan n'a pas :
// un grain répété, lu seulement de près, et une couche posée sur ce qui regarde le ciel (neige, cendre).

uniform sampler2D couleur : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teinte = vec3(1.0);
uniform float rugosite = 0.92;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D grain_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
/// Couleur moyenne de l'image du grain : il éclaircit et assombrit, sans changer la teinte.
uniform vec3 grain_moyenne = vec3(0.3);
uniform float grain_m = 4.0;        // mètres couverts par une image
uniform float grain_force = 0.0;    // 0 : aucun
uniform float grain_fin_m = 45.0;   // plus loin, il n'est plus lu
uniform sampler2D couche : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 couche_teinte = vec3(1.0);
uniform float couche_m = 4.0;
uniform float couche_seuil = 2.0;   // 1 : seulement à plat, 0 : aussi sur les murs ; au-dessus de 1, aucune
uniform float couche_douceur = 0.1;
varying vec3 lieu;
varying vec3 normale;

void vertex() {
	lieu = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 teint = texture(couleur, UV).rgb * teinte;
	vec3 t = vec3(texture(relief, UV).xy * 2.0 - 1.0, 0.0);
	t.z = sqrt(max(0.0, 1.0 - dot(t.xy, t.xy)));
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(TANGENT * t.x + BINORMAL * t.y + NORMAL * t.z, 0.0)).xyz);
	float pres = grain_force * (1.0 - smoothstep(grain_fin_m * 0.5, grain_fin_m, length(VERTEX)));
	if (pres > 0.01) {
		vec3 w = pow(abs(normale), vec3(5.0));
		w /= w.x + w.y + w.z;
		vec3 p = lieu / grain_m;
		vec3 g = texture(grain, p.zy).rgb * w.x + texture(grain, p.xz).rgb * w.y + texture(grain, p.xy).rgb * w.z;
		teint *= mix(vec3(1.0), clamp(g / max(grain_moyenne, vec3(0.02)), 0.25, 2.2), pres);
		vec2 a = (texture(grain_relief, p.zy).xy * 2.0 - 1.0) * pres;
		vec2 b = (texture(grain_relief, p.xz).xy * 2.0 - 1.0) * pres;
		vec2 c = (texture(grain_relief, p.xy).xy * 2.0 - 1.0) * pres;
		n = normalize(n + vec3(0.0, -a.y, a.x) * w.x + vec3(b.x, 0.0, -b.y) * w.y + vec3(c.x, -c.y, 0.0) * w.z);
	}
	if (couche_seuil <= 1.0) {
		vec3 dessus = texture(couche, lieu.xz / couche_m).rgb;
		float tache = dot(texture(couche, lieu.xz / (couche_m * 5.3)).rgb, vec3(0.333)) - 0.5;
		float c = smoothstep(couche_seuil - couche_douceur, couche_seuil + couche_douceur, n.y + tache * 0.35);
		teint = mix(teint, dessus * couche_teinte, c);
		n = normalize(mix(n, normale, c * 0.6));
	}
	ALBEDO = teint;
	ROUGHNESS = rugosite;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
