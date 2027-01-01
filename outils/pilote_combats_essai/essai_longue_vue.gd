extends "res://outils/pilote_alpha.gd"
## essai_longue_vue.gd — La longue-vue prise en main par mégarde : le pilote la range-t-il, et marche-t-il
## encore ? Deux cas : en main, puis visée ouverte (clic droit tenu). ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.
## La longue-vue se prend par la touche V, comme un joueur : rien n'est écrit dans le jeu.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | longue-vue prise par mégarde | NE PROUVE PAS UNE QUÊTE")
	var verts := 0
	for visee: bool in [false, true]:
		_envoyer_la_touche(KEY_V, true)
		await process_frame
		_envoyer_la_touche(KEY_V, false)
		await process_frame
		var prise: bool = root.get_node("Joueur").longue_vue_en_main
		var ouverte := false
		if visee:
			_souris(Vector2(root.size) / 2.0, MOUSE_BUTTON_RIGHT, true)
			for i in 28:
				await process_frame
				ouverte = ouverte or paused
		for i in 200:
			await process_frame
		var de := _joueur.global_position
		_touche(KEY_S if visee else KEY_W, true)  # l'aller, puis le retour : pas contre le même mur
		for i in 90:
			await process_frame
		_touche(KEY_S if visee else KEY_W, false)
		var loin := de.distance_to(_joueur.global_position)
		var vert: bool = prise and not root.get_node("Joueur").longue_vue_en_main and not paused and loin > 1.0
		verts += int(vert)
		print("LONGUE-VUE | %s | %s | prise %s, visée ouverte %s, rangée %s, marche ensuite de %.1f m" % ["VERT" if vert else "ROUGE",
			"visée" if visee else "en main", prise, ouverte, not root.get_node("Joueur").longue_vue_en_main, loin])
	quit(0 if verts == 2 else 1)
