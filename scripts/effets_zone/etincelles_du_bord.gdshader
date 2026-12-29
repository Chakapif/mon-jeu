// Ce qui reste du rayon : de petits éclairs courent un instant le long du trou. Des carrés
// debout sur le bord (sol_brise.gd, rideaux()) ; UV2.x : place le long, en mètres.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform float haut_m = 0.7;
uniform float dure_s = 1.3;
uniform float age = 0.0;

void vertex() {
	VERTEX.y += UV.y * haut_m - 0.15;
}

void fragment() {
	float x = UV2.x;
	float saccade = floor(TIME * 14.0);
	float trait = textureLod(bruit, vec2(x * 0.16, saccade * 0.37), 0.0).r * 0.6 + textureLod(bruit, vec2(x * 0.7, saccade * 0.61), 0.0).b * 0.35;
	float reste = 1.0 - clamp(age / dure_s, 0.0, 1.0);
	// Par bouts seulement, et de moins en moins.
	float seuil = mix(0.82, 0.56, reste);
	float ici = smoothstep(seuil, seuil + 0.05, textureLod(bruit, vec2(x * 0.06 + saccade * 0.13, saccade * 0.29), 0.0).r);
	float loin = abs(UV.y - 0.1 - trait * 0.75);
	float fil = max(fwidth(UV.y) * 0.7, 0.012);
	float arc = 1.0 - smoothstep(fil, fil * 2.2, loin);
	ALBEDO = (vec3(0.9, 0.85, 1.0) * arc * 1.2 + magie * exp(-loin * 11.0) * 0.6) * ici * reste;
}
