extends "res://outils/pilote_alpha.gd"
## essai_coffre.gd — Le coffre de l'aube, tout de suite : les étapes de la quête 11 avant la nuit sont PASSÉES
## D'OFFICE, le jeu ouvre la gorge, le héros est POSÉ en « ou=x,y,z » et l'aube est APPELÉE (nuit._voir_l_aube,
## comme test_grand_siege.gd). Le pilote joue la suite seul : le coffre, Roland, le retour.
## ESSAI CIBLÉ, AVEC AIDE DÉCLARÉE, NE PROUVE PAS UNE QUÊTE.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | coffre de l'aube | étapes passées, héros posé, aube appelée | NE PROUVE PAS UNE QUÊTE")
	var der = _histoire.deroulement
	_l_aube_d_office()
	for id: String in ["defile", "gue", "village", "abbaye", "route"]:
		if der.cle_de_l_etape() == "11_la_nuit_du_grand_siege/" + id:
			der.finir_etape(id)
			await _attendre(0.2)
	await super._jouer_l_histoire()


func _l_aube_d_office() -> void:
	var ou := Vector3(-10.0, 6.6, 60.0)
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("ou="):
			var v := mot.substr(3).split_floats(",")
			ou = Vector3(v[0], v[1], v[2])
	var nuit: Node = null
	for i in 60 * 120:
		await physics_frame
		nuit = null
		if current_scene != null and current_scene.scene_file_path.contains("grand_siege"):
			for n: Node in current_scene.find_children("*", "", true, false):
				if n.has_method("_voir_l_aube"):
					nuit = n
		if nuit != null and nuit.heros() != null and _histoire != null and is_instance_valid(_histoire) \
				and _histoire.deroulement.cle_de_l_etape() == "11_la_nuit_du_grand_siege/nuit":
			break
	if nuit == null:
		print("COFFRE | ROUGE | la gorge ne s'est pas ouverte")
		quit(1)
		return
	for i in 240:
		await physics_frame
	nuit.heros().global_position = ou
	nuit.heros().velocity = Vector3.ZERO
	nuit._voir_l_aube()
	print("COFFRE | aube appelée, héros posé en %s" % ou)
