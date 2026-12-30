shader_type spatial;
// La lueur qui monte d'un objet divin (halo_divin.gd) : dense au milieu, rien au bord, et des
// volutes lentes. Elle s'ajoute à l'image : l'objet reste net au travers. De loin, elle monte
// plus haut et brille plus : c'est elle qui dit qu'un objet divin est là.
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;

uniform sampler2D usure : filter_linear_mipmap, repeat_enable;
uniform vec3 lumiere : source_color = vec3(1.0, 0.7, 0.28);
uniform float force = 0.4;
uniform float haut_m = 1.1;     // du cylindre
uniform float monte_loin = 1.4; // en plus, en hauteurs, à douze mètres
uniform float force_loin = 1.6;

varying float loin;

void vertex() {
	loin = smoothstep(3.0, 12.0, distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz));
	VERTEX.y = (VERTEX.y + haut_m * 0.5) * (1.0 + monte_loin * loin) - haut_m * 0.5;
	VERTEX.xz *= 1.0 + 0.4 * loin;
}

void fragment() {
	float milieu = pow(clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.5);
	float haut = 1.0 - clamp(UV.y * 2.0, 0.0, 1.0);  // les côtés d'un CylinderMesh : 0 en haut, 0,5 en bas
	float monte = smoothstep(0.0, 0.12, haut) * pow(1.0 - haut, 1.6);
	float volutes = texture(usure, vec2(UV.x * 2.0 + haut * 0.15, haut * 0.5 - TIME * 0.035)).r;
	ALBEDO = lumiere;
	ALPHA = force * (1.0 + force_loin * loin) * milieu * monte * (0.35 + 1.1 * volutes);
}
