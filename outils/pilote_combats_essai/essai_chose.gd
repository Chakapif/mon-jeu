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
	if voulue.begins_with("geste:"):
		await _jouer_le_geste(der, voulue.substr(6))
		return
	print("ESSAI CIBLÉ | %s | les étapes d'avant passées d'office | NE PROUVE PAS UNE QUÊTE" % voulue)
	for garde in 20:
		var cle: String = der.cle_de_l_etape()
		# Les étapes d'avant, dans la même quête ou celle d'avant (la 16 s'atteint depuis la fin de la 15).
		if cle == voulue or cle == "" or cle.get_slice("/", 0) > voulue.get_slice("/", 0):
			break
		der.finir_etape(cle.get_slice("/", 1))
		await _attendre(0.2 if cle.begins_with("11_") else 0.5)  # la route de la 11 part pour la gorge au bout de trois secondes
	if der.cle_de_l_etape() != voulue:
		print("CHOSE | %s | ROUGE | pas atteinte, à %s" % [voulue, der.cle_de_l_etape()])
		quit(1)
		return
	_cle_en_cours = voulue
	if voulue in ["10_les_dix_vagues/etal", "10_les_dix_vagues/mercenaires"]:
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


var _lignes_du_jeu: PackedStringArray = []


## Le geste seul, l'étape n'étant pas en cours (sur cette version elle passe d'elle-même) : fait, et la
## ligne du journal qui la finirait est-elle écrite ?   chose=geste:14_vorndrak/longue_vue
func _jouer_le_geste(der, cle: String) -> void:
	print("ESSAI CIBLÉ | geste %s, hors de son étape | NE PROUVE PAS UNE QUÊTE" % cle)
	var etape := {}
	for e: Dictionary in load("res://scripts/histoire/recit.gd").quete(cle.get_slice("/", 0)).get("etapes", []):
		if str(e["id"]) == cle.get_slice("/", 1):
			etape = e
	if cle.get_slice("/", 1) in ["oeuf", "dragon"]:
		# L'œuf que Vorndrak laisse en tombant : posé par la commande du jeu, puis tout se fait à la main.
		print("ESSAI CIBLÉ | /oeuf -> %s ; état « %s »" % [_commande("/oeuf"), _joueur_commun.dragon.get("etape", "")])
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes_du_jeu.append(l))
	_cle_en_cours = der.cle_de_l_etape()
	var choses = _choses()
	choses._der = der
	choses._cle = der.cle_de_l_etape()
	var trace := RegEx.create_from_string(str(etape["trace"]))
	var depuis := _temps
	await _attendre(1.0)
	choses.call(choses.ETAPES[cle], etape)
	while _temps - depuis < 480.0 and not _fini_sur_mort:
		await _attendre(1.0)
		var vue := ""
		for l in _lignes_du_jeu:
			if trace.search(l) != null:
				vue = l
		if vue != "":
			await _attendre(3.0)
			print("CHOSE | geste %s | VERT | %d s, vie %d %% : %s, arme %s" % [cle, roundi(_temps - depuis), roundi(_part_de_vie() * 100), vue.left(120), _personnage().equipement.obtenir("arme")])
			quit(0)
			return
	print("CHOSE | geste %s | ROUGE | %d s, la ligne attendue n'est pas venue" % [cle, roundi(_temps - depuis)])
	quit(1)
