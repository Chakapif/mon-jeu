shader_type canvas_item;
// Un titre dans la braise : rouge sombre au pied, plus vif en haut, rongé par l'ombre.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 haut : source_color = vec3(0.89, 0.34, 0.16);
uniform vec3 bas : source_color = vec3(0.37, 0.06, 0.03);
uniform float corps = 68.0;   // hauteur de la police, en pixels
uniform float milieu = 360.0; // où passe la ligne, en pixels

varying vec2 lieu;

void vertex() {
	lieu = VERTEX;
}

void fragment() {
	float h = clamp((milieu + corps * 0.36 - lieu.y) / (corps * 0.72), 0.0, 1.0);
	float couve = texture(bruit, lieu / 330.0 + vec2(0.0, TIME * 0.05)).r;
	float fin = texture(bruit, lieu / 90.0).b;
	float chaud = clamp(h * 0.75 + (couve - 0.45) * 1.1, 0.0, 1.0);
	COLOR.rgb = mix(bas, haut, chaud) * (0.75 + 0.5 * fin);
	COLOR.a *= smoothstep(0.10, 0.30, fin + couve * 0.5);
}
