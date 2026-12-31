extends "res://outils/pilote_alpha.gd"
## essai_chose.gd — Une seule étape en chemin, faite aux touches. Les étapes d'avant dans la même quête sont
## PASSÉES D'OFFICE (deroulement.finir_etape). ESSAI CIBLÉ, AVEC AIDE DÉCLARÉE, NE PROUVE PAS UNE QUÊTE.
##   … -- traversee=arbalete partie=res://<partie à cette quête> reprise=essai chose=12_le_visiteur/breche


func _jouer_l_histoire() -> void:
	var voulue := ""
	for mot in OS.get_cmdline_user_args():
		if mot.begins_with("chose="):
			voulue = mot.substr(6)
	var der = _histoire.deroulement
	print("ESSAI CIBLÉ | %s | les étapes d'avant passées d'office | NE PROUVE PAS UNE QUÊTE" % voulue)
	for garde in 20:
		var cle: String = der.cle_de_l_etape()
		if cle == voulue or cle.get_slice("/", 0) != voulue.get_slice("/", 0):
			break
		der.finir_etape(cle.get_slice("/", 1))
		await _attendre(0.5)
	if der.cle_de_l_etape() != voulue:
		print("CHOSE | %s | ROUGE | pas atteinte, à %s" % [voulue, der.cle_de_l_etape()])
		quit(1)
		return
	_cle_en_cours = voulue
	if voulue == "10_les_dix_vagues/etal":
		# Les vagues d'avant ont été sautées : la première partirait dans la seconde. La pause est celle du jeu.
		var vagues: Node = null
		for n: Node in root.find_children("*", "", true, false):
			if n.get_script() != null and str(n.get_script().resource_path).ends_with("dix_vagues.gd"):
				vagues = n
		if vagues != null:
			vagues._pause = float(vagues.reglages.get("pause_s", 90.0))
			print("ESSAI CIBLÉ | pause entre deux vagues remise à %d s, comme en jeu" % vagues._pause)
	var depuis := _temps
	await _attendre(1.0)
	var etape: Dictionary = der.etape_en_cours()
	await _choses().faire(der, etape, voulue)
	await _attendre(0.5)
	var faite: bool = _choses().vraiment(voulue, etape)
	var passe := str(der.memoire().valeur("passe:" + voulue, "faite"))
	print("CHOSE | %s | %s | %d s, vie %d %%, laissée ou faite : « %s », étape suivante %s, arme %s, héros en %s" % [voulue, "VERT" if faite else "ROUGE",
		roundi(_temps - depuis), roundi(_part_de_vie() * 100), passe, der.cle_de_l_etape(), _personnage().equipement.obtenir("arme"), _arrondi(_joueur.global_position) if _heros_la() else "?"])
	quit(0 if faite else 1)
