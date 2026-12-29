shader_type spatial;
// Le nuage noir du cercle : de gros lobes sombres dont le bord s'effiloche. « eclair » le
// fait luire de l'intérieur quand la foudre tombe ; « densite » le dissipe.
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D bruit : repeat_enable, filter_linear_mipmap;
uniform vec3 sombre : source_color = vec3(0.035, 0.04, 0.055);
uniform vec3 clair : source_color = vec3(0.2, 0.22, 0.27);
uniform vec3 lueur : source_color = vec3(0.62, 0.7, 1.0);
uniform float densite : hint_range(0.0, 1.0) = 1.0;
uniform float eclair = 0.0;

varying vec3 place;
varying float dessous;
varying float graine;  // une par lobe

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	graine = INSTANCE_CUSTOM.r;
	dessous = clamp(0.5 - NORMAL.y * 0.5, 0.0, 1.0);
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 la = place.xz * 0.013 + vec2(place.y * 0.02, graine);
	float gros = texture(bruit, la + vec2(TIME * 0.004, 0.0)).r;
	float fin = texture(bruit, la * 3.3 - vec2(TIME * 0.009, graine)).r;
	float matiere = gros * 0.65 + fin * 0.35;
	ALPHA = smoothstep(0.12, 0.62, face * (0.55 + matiere * 0.9)) * densite;
	ALBEDO = mix(sombre, clair, smoothstep(0.3, 0.8, matiere) * (1.0 - 0.75 * dessous))
		+ lueur * eclair * (0.25 + matiere) * smoothstep(0.2, 1.0, face);
}
