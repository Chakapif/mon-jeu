shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx, shadows_disabled;
// L'eau noire d'un lac souterrain : une clarté propre, et le reflet étiré de la cascade,
// calculé sans miroir. Transparente au bord, sombre au milieu.
uniform sampler2D ondes : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D profondeur : hint_depth_texture, filter_nearest;
uniform vec3 fond : source_color = vec3(0.02, 0.085, 0.1);
uniform vec3 bord : source_color = vec3(0.08, 0.16, 0.16);
uniform float motif = 3.2;
uniform float vagues = 0.05;
uniform float trouble = 5.0;
uniform float lueur = 0.55;
uniform vec3 reflet : source_color = vec3(0.5, 0.72, 0.86);
/// Pied de ce qui se reflète, dans le repère du plan d'eau (x, z) ; sa hauteur et sa largeur (m).
uniform vec2 reflet_lieu = vec2(-0.1, -7.0);
uniform float reflet_haut = 13.0;
uniform float reflet_large = 2.2;
uniform float reflet_rides = 0.42;
varying vec3 lieu;
varying vec3 source;

void vertex() {
	lieu = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	source = (MODEL_MATRIX * vec4(reflet_lieu.x, 0.0, reflet_lieu.y, 1.0)).xyz;
}

void fragment() {
	vec2 p = lieu.xz / motif;
	NORMAL_MAP = mix(texture(ondes, p + TIME * 0.008).xyz, texture(ondes, p.yx * 1.7 - TIME * 0.011).xyz, 0.5);
	NORMAL_MAP_DEPTH = vagues;
	float d = texture(profondeur, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d * 2.0 - 1.0;
#endif
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float eau = max(0.0, VERTEX.z - q.z / q.w);
	float k = 1.0 - exp(-eau * trouble);
	ALBEDO = mix(bord, fond, k);
	ALPHA = clamp(k + 0.35 + 0.6 * pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0), 0.0, 0.98) * smoothstep(0.0, 0.08, eau);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	vec3 vue = normalize(lieu - CAMERA_POSITION_WORLD);
	vec2 ride = (mix(texture(ondes, p * 3.0 + TIME * 0.02).xy, texture(ondes, p.yx * 5.0 - TIME * 0.03).xy, 0.5) * 2.0 - 1.0) * reflet_rides;
	vec3 r = reflect(vue, normalize(vec3(ride.x, 1.0, ride.y)));
	vec2 vers = source.xz - lieu.xz;
	float loin = length(vers);
	float cote = (r.x * vers.y - r.z * vers.x) / max(length(r.xz) * loin, 0.001) * loin / reflet_large;
	float haut = r.y / max(length(r.xz), 0.001) * loin / reflet_haut;
	float miroir = 0.10 + 0.9 * pow(1.0 - max(-vue.y, 0.0), 4.0);
	EMISSION = ALBEDO * lueur * 0.4 + reflet * exp(-cote * cote) * (1.0 - smoothstep(0.75, 1.1, haut)) * step(0.0, dot(r.xz, vers)) * miroir;
}
