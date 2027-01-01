extends "res://outils/pilote_alpha.gd"
## essai_partie_fabriquee.gd — Fabrique une partie à l'étape « dragon » de la 16 : dragon adulte, pas monté.
## Parti d'une vraie partie d'un pilote, juste après la 15, il ne fait qu'attendre que le petit grandisse,
## puis enregistre et recopie la partie dans essais/partie_fabriquee.json, avec ce qu'elle contient.
## PARTIE D'ESSAI, jamais celle d'un joueur. NE PROUVE PAS UNE QUÊTE.

const SORTIE := "res://essais/partie_fabriquee.json"


## La cuirasse de Vorndrak reste au sac : il n'enfile rien.
func _s_equiper_du_sac() -> void:
	pass


func _porter_le_meilleur() -> void:
	pass


func _jouer_l_histoire() -> void:
	var der = _histoire.deroulement
	_cle_en_cours = der.cle_de_l_etape()
	var depuis := _temps
	while _temps - depuis < 500.0 and not (str(_joueur_commun.dragon.get("etape", "")) == "grand" and der.cle_de_l_etape() == "16_les_cinq_prisonniers/dragon"):
		_cle_en_cours = der.cle_de_l_etape()
		await _se_defendre(null)
		await _attendre(1.0)
	await _attendre(3.0)
	var monture := get_first_node_in_group("dragon_allie")
	var en_selle: bool = monture != null and monture.get("en_selle") == true
	_auto.demander_sauvegarde()
	await _attendre(3.0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SORTIE.get_base_dir()))
	var texte := FileAccess.get_file_as_string(PARTIE)
	var f := FileAccess.open(SORTIE, FileAccess.WRITE)
	f.store_string(texte)
	f.close()
	var lue: Dictionary = JSON.parse_string(texte)
	var faits: Dictionary = lue["partie"]["joueur"]["histoire"]["faits"]
	var dragons: PackedStringArray = []
	for e: Node in get_nodes_in_group("ennemis"):
		if e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) in ["dragon_boss", "vorndrak"]:
			dragons.append("%s %s en %s" % [e.name, "vivante" if e.est_vivant() else "morte", _arrondi(e.global_position)])
	var bon: bool = der.cle_de_l_etape() == "16_les_cinq_prisonniers/dragon" and str(lue["partie"]["joueur"]["dragon"].get("etape", "")) == "grand" and not en_selle
	print("PARTIE FABRIQUÉE | %s | étape %s | dragon %s, %s | maison %d pièces | cuirasse de Vorndrak au sac : %s | morts retenus : %s | au lac : %s | %d octets, empreinte %s" % [
		"BONNE" if bon else "ROUGE", der.cle_de_l_etape(), lue["partie"]["joueur"]["dragon"], "monté" if en_selle else "pas monté",
		(lue["compte"]["maison"] as Array).size(), (lue["partie"]["joueur"]["inventaire"] as Dictionary).keys().filter(func(k: String) -> bool: return k.begins_with("cuirasse:epique")),
		faits.keys().filter(func(k: String) -> bool: return k.begins_with("mort:")), ", ".join(dragons) if not dragons.is_empty() else "personne", texte.length(), texte.sha256_text().left(12)])
	quit(0 if bon else 1)
