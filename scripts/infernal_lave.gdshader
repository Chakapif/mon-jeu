shader_type spatial;
// Le corps de l'infernal de lave, en une seule passe : sa pierre, ses fentes, et la lave qui vit
// dedans. Des coulées plus chaudes glissent vers le bas et son feu respire. L'image « fentes » dit
// où est le feu ; le bruit bouge. « vif » : 1 vivant, 0 mort, il ne reste que des braises.

uniform sampler2D pierre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rugosite : hint_roughness_g, filter_linear_mipmap, repeat_enable;
uniform sampler2D fentes : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 milieu = vec3(0.3, 1.0, 0.1);
uniform vec3 coeur = vec3(0.9, 1.0, 0.75);
uniform float force = 1.0;
uniform float vif = 1.0;

const float BRAISE_MORTE = 0.04;  // ce qui reste du feu de ses fentes, une fois mort

varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	ALBEDO = texture(pierre, UV).rgb;
	NORMAL_MAP = texture(relief, UV).rgb;
	ROUGHNESS = texture(rugosite, UV).g;
	vec3 feu = texture(fentes, UV).rgb;
	float chaud = max(feu.r, feu.g);
	vec2 ici = vec2(place.x + place.z * 0.8, place.y);
	float a = texture(bruit, ici * 0.55 + vec2(0.02, 0.11) * TIME).r;
	float b = texture(bruit, ici * 1.35 + vec2(-0.05, 0.19) * TIME).b;
	float coule = smoothstep(0.50, 0.95, a * 0.6 + b * 0.75);
	float souffle = 0.6 + 0.4 * sin(TIME * 1.9 + place.y * 2.0);
	vec3 coulees = mix(milieu, coeur, coule) * smoothstep(0.25, 0.9, chaud) * (coule * 1.5 + souffle * 0.25);
	EMISSION = feu * force * mix(BRAISE_MORTE, 1.0, vif) + coulees * vif;
}
