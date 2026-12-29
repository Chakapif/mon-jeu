// Le vrai sol, relu à l'écran là où il se trouve au repos : quel que soit le boss, c'est sa
// dalle, avec sa lumière et ses ombres, qui se soulève ou se tord. RELIT_ECRAN absent :
// une pierre de la couleur donnée, pour les machines où relire l'écran coûte trop.
uniform vec3 pierre : source_color = vec3(0.3, 0.29, 0.36);
#ifdef RELIT_ECRAN
uniform sampler2D ecran : hint_screen_texture, repeat_disable, filter_linear;
#endif

vec2 a_l_ecran(vec3 point, mat4 vers_ecran) {
	vec4 la = vers_ecran * vec4(point, 1.0);
	return la.xy / max(la.w, 0.001) * 0.5 + 0.5;
}

vec3 sol_vu(vec2 uv, vec3 sinon) {
#ifdef RELIT_ECRAN
	vec2 bord = min(uv, 1.0 - uv);
	return mix(sinon, textureLod(ecran, clamp(uv, 0.001, 0.999), 0.0).rgb, smoothstep(0.0, 0.03, min(bord.x, bord.y)));
#else
	return sinon;
#endif
}
