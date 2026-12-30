// La lumière qui jaillit des fentes quand le sol éclate. Des carrés debout
// (sol_brise.gd, rideaux()) ; UV.y : hauteur, de 0 à 1.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 couleur : source_color = vec3(1.0, 0.16, 0.12);
uniform vec3 magie : source_color = vec3(0.4, 0.2, 1.0);
uniform vec2 origine;
uniform float portee = 10.0;
uniform float onde_s = 0.12;
uniform float haut_m = 1.8;
uniform float age = 0.0;

varying float force;
varying vec2 lu;

void vertex() {
	float t = age - length(VERTEX.xz - origine) / portee * onde_s;
	force = step(0.0, t) * exp(-t * 7.0);
	lu = vec2(VERTEX.x + VERTEX.z, UV.y);
	VERTEX.y += UV.y * haut_m * clamp(t / 0.05, 0.0, 1.0);
}

void fragment() {
	float n = texture(bruit, vec2(lu.x * 0.3, lu.y * 0.08 - age * 0.6)).b;
	float monte = pow(1.0 - lu.y, 1.8) * smoothstep(0.15, 0.6, n);
	ALBEDO = mix(magie, couleur, pow(1.0 - lu.y, 3.0)) * monte * force * 0.9;
}
