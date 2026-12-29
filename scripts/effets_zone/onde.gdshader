// Une onde à plat qui court jusqu'au bord exact de la zone, puis s'éteint. Son front est
// déchiré vers l'intérieur : il touche le bord par endroits, sans jamais le dépasser.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform float age = 0.0;
uniform float duree_s = 0.32;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float k = clamp(age / duree_s, 0.0, 1.0);
	float front = 1.0 - (1.0 - k) * (1.0 - k);
	float n = textureLod(bruit, vec2(atan(p.y, p.x) / TAU * 3.0, r * 0.7 - age), 1.5).b;
	float tour = atan(p.y, p.x) / TAU;
	float creux = 0.6 * textureLod(bruit, vec2(tour * 2.0, 0.13 + age * 0.5), 0.0).r + 0.4 * textureLod(bruit, vec2(tour * 7.0, 0.71 - age * 0.8), 0.0).r;
	front *= 1.0 - 0.2 * smoothstep(0.3, 0.7, creux);
	float dedans = 1.0 - smoothstep(front - 0.02, front, r);
	float trait = exp(-(front - r) * 26.0) * dedans * (1.0 - smoothstep(0.35, 0.75, creux)) * (0.35 + 1.3 * n);
	float voile = exp(-(front - r) * 7.0) * dedans * n;
	float fin = (1.0 - k) * (1.0 - k) + 0.25 * (1.0 - k);
	ALBEDO = (mix(magie, vec3(1.0), 0.3) * trait * 1.8 + mix(magie, couleur, 0.35) * voile * 0.45) * fin;
	ALPHA = voile * 0.35 * fin;
}
