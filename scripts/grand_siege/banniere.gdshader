shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
// Une longue flamme d'étoffe, fendue au bout, tenue par un bord (UV.x = 0) : elle claque au vent.
// Unie, sans aucun signe.

uniform vec3 etoffe : source_color = vec3(0.52, 0.07, 0.05);
uniform float horloge = 0.0;
uniform float vent = 0.6;       // 0 : elle pend un peu, 1 : au galop

void vertex() {
	float libre = UV.x;
	float t = horloge * (5.0 + 5.0 * vent);
	float onde = sin(t - libre * 7.0) + 0.45 * sin(t * 1.9 - libre * 13.0 + UV.y * 2.0);
	VERTEX.x += onde * 0.20 * libre;
	VERTEX.y += (0.5 * sin(t * 0.7 - libre * 4.0) * 0.16 - (1.0 - vent) * 0.55 * libre) * libre;
	NORMAL = normalize(NORMAL + vec3(0.0, 0.0, 0.7 * cos(t - libre * 7.0) * libre));
}

void fragment() {
	float coupe = abs(UV.y - 0.5) * 2.0;
	if (UV.x > 0.58 && coupe < (UV.x - 0.58) / 0.42 * 0.62) {  // la fente
		discard;
	}
	ALBEDO = etoffe * (0.75 + 0.25 * sin(UV.x * 90.0) * sin(UV.y * 60.0));
	ROUGHNESS = 0.95;
	BACKLIGHT = etoffe * 0.5;   // le soleil passe au travers
}
