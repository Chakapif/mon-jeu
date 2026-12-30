shader_type spatial;
// Le nuage noir du cercle : de grosses bouffées tournées vers la caméra, sombres dessous, à
// peine éclairées dessus, qui dérivent sans jamais s'en aller. « eclair » le fait luire de
// l'intérieur quand la foudre tombe ; « densite » le dissipe.
// INSTANCE_CUSTOM : l'image de la planche, l'angle, la hauteur dans le nuage (0 dessous), un tirage.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D planche : filter_linear_mipmap, repeat_disable;
uniform vec3 sombre : source_color = vec3(0.045, 0.05, 0.065);
uniform vec3 clair : source_color = vec3(0.27, 0.29, 0.35);
uniform vec3 lueur : source_color = vec3(0.62, 0.7, 1.0);
uniform float densite : hint_range(0.0, 1.0) = 1.0;
uniform float eclair = 0.0;
uniform float opacite = 0.8;

varying flat vec4 tirage;

void vertex() {
	tirage = INSTANCE_CUSTOM;
	vec3 centre = MODEL_MATRIX[3].xyz + vec3(sin(TIME * 0.05 + tirage.w * TAU), 0.0, cos(TIME * 0.04 + tirage.w * 5.0)) * 1.6;
	float taille = length(MODEL_MATRIX[0].xyz);
	float angle = tirage.y + sin(TIME * 0.03 + tirage.w * TAU) * 0.15;
	vec2 p = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * VERTEX.xy * taille;
	// Plus larges que hautes, vues de côté ; rondes, vues d'en dessous.
	p.y *= mix(0.62, 1.0, abs(INV_VIEW_MATRIX[2].y));
	VERTEX = INV_VIEW_MATRIX[0].xyz * p.x + INV_VIEW_MATRIX[1].xyz * p.y;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(centre, 1.0));
}

void fragment() {
	float rang = floor(tirage.x * 63.99);
	vec2 la = (vec2(mod(rang, 8.0), floor(rang / 8.0)) + clamp(UV, 0.02, 0.98)) / 8.0;
	vec4 fumee = texture(planche, la);
	float corps = smoothstep(0.05, 0.75, fumee.a) * smoothstep(1.0, 0.55, length(UV * 2.0 - 1.0));
	float jour = smoothstep(0.12, 0.62, fumee.r) * mix(0.3, 1.0, tirage.z);
	ALBEDO = mix(sombre, clair, jour) + lueur * eclair * (0.12 + 0.6 * fumee.r);
	ALPHA = corps * opacite * densite;
}
