// Des lambeaux de nuage qui passent entre les pics : des nappes debout, tournées vers la
// caméra, jamais plus près que « pres_m ». INSTANCE_CUSTOM : quatre tirages.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D profondeur : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 teinte : source_color = vec3(0.24, 0.27, 0.33);
uniform vec3 lueur : source_color = vec3(0.72, 0.80, 1.0);
uniform float eclat = 0.0;
uniform float opacite = 0.55;
uniform float densite = 1.0;
uniform float pres_m = 14.0;
uniform float loin_m = 34.0;

varying float sort;

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	centre += vec3(sin(TIME * 0.05 + INSTANCE_CUSTOM.x * TAU), 0.0, cos(TIME * 0.04 + INSTANCE_CUSTOM.y * TAU)) * 6.0;
	vec3 droite = INV_VIEW_MATRIX[0].xyz;
	droite = normalize(vec3(droite.x, 0.0, droite.z) + vec3(0.0001));
	float large = mix(26.0, 58.0, INSTANCE_CUSTOM.z);
	float haut = large * mix(0.22, 0.36, INSTANCE_CUSTOM.w);
	vec3 monde = centre + droite * (UV.x - 0.5) * large + vec3(0.0, (0.5 - UV.y) * haut, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(monde, 1.0)).xyz;
	sort = INSTANCE_CUSTOM.x * 5.0 + INSTANCE_CUSTOM.y;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float a = texture(bruit, vec2(UV.x * 0.30 + sort + TIME * 0.004, UV.y * 0.13 + sort)).r;
	float b = texture(bruit, vec2(UV.x * 0.85 + sort - TIME * 0.007, UV.y * 0.42)).g;
	float corps = smoothstep(0.25, 0.8, (a * 0.6 + b * 0.4) * 1.3 - dot(c, c) * 0.55 + 0.05);
	vec4 fond = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, texture(profondeur, SCREEN_UV).r) * 2.0 - 1.0, 1.0);
	float dessous = VERTEX.z - fond.z / fond.w;
	ALBEDO = teinte * (0.75 + 0.5 * b + 0.35 * (0.5 - UV.y)) + lueur * eclat * 0.25;
	ALPHA = corps * opacite * densite * smoothstep(pres_m, loin_m, length(VERTEX)) * smoothstep(0.0, 6.0, dessous)
		* smoothstep(1.0, 0.75, length(c));
}
