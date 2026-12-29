// Un grand éclair, très loin : un ruban tourné vers la caméra, un cœur blanc et mince, un halo.
// NORMAL : le sens du trait. UV.x : 0 au départ, 1 au bout ; UV.y : le côté. COLOR.r : grosseur.
// « age » en secondes : il descend, éclaire, et s'éteint doucement.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 coeur : source_color = vec3(0.93, 0.95, 1.0);
uniform vec3 halo : source_color = vec3(0.55, 0.58, 1.0);
uniform float large_m = 5.0;
uniform float descend_s = 0.14;
uniform float duree_s = 0.75;
uniform float age = 9.0;
uniform float force = 1.0;

varying float grosseur;

void vertex() {
	vec3 ici = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 sens = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 cote = normalize(cross(sens, CAMERA_POSITION_WORLD - ici) + vec3(0.0001));
	ici += cote * UV.y * large_m * COLOR.r;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(ici, 1.0)).xyz;
	grosseur = COLOR.r;
}

void fragment() {
	float r = abs(UV.y);
	float la = 1.0 - smoothstep(age / descend_s - 0.06, age / descend_s, UV.x);
	// Les branches s'éteignent d'abord, le tronc garde une lueur.
	float reste = pow(clamp(1.0 - age / duree_s, 0.0, 1.0), mix(3.2, 1.5, grosseur));
	float fil = smoothstep(0.16, 0.04, r);
	float lueur = pow(1.0 - r, 3.0) * 0.42;
	ALBEDO = (coeur * fil + halo * lueur) * la * reste * force * mix(0.55, 1.0, grosseur);
}
