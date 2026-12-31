extends "res://outils/pilote_alpha.gd"
## essai_partie_relue.gd — Une partie enregistrée par une version s'ouvre-t-elle sans écart sur celle-ci ?
## Lit le fichier, ouvre la carte comme le pilote, et compare aussitôt : quête, étape, niveau, équipement,
## sac, or, talents, coffre. Rien n'est joué ni écrit.
##   … -- traversee=arbalete partie=res://alpha_reprise/partie.json reprise=essai


func _s_equiper_du_sac() -> void:
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_partie_de_depart))
	var avant: Dictionary = lu["partie"]["joueur"]
	var apres: Dictionary = JSON.parse_string(JSON.stringify(_joueur_commun.vers_dictionnaire()))
	var ecarts := 0
	for cle: String in avant:
		var a := {}
		var b := {}
		_a_plat_dans(avant[cle], cle, a)
		_a_plat_dans(apres.get(cle), cle, b)
		var dits: PackedStringArray = []
		for k: String in a:
			if not b.has(k):
				dits.append("%s : %s, puis rien" % [k, a[k]])
			elif str(a[k]) != str(b[k]):
				dits.append("%s : %s, puis %s" % [k, a[k], b[k]])
		for k: String in b:
			if not a.has(k):
				dits.append("%s : rien, puis %s" % [k, b[k]])
		ecarts += dits.size()
		print("PARTIE | %s | %d valeurs, %d écart(s)%s" % [cle, a.size(), dits.size(), " : " + " ; ".join(dits).left(900) if not dits.is_empty() else ""])
	var compte: Dictionary = lu.get("compte", {})
	print("PARTIE | coffre dans le fichier : %s" % str(compte.get("coffre", compte.keys())).left(300))
	for nom in ["coffre", "coffre_personnel", "coffre_commun"]:
		if _joueur_commun.get(nom) != null and _joueur_commun.get(nom).has_method("vers_dictionnaire"):
			print("PARTIE | %s dans le jeu : %s" % [nom, str(_joueur_commun.get(nom).vers_dictionnaire()).left(300)])
	_histoire = root.get_node_or_null("Histoire")
	var der = _histoire.deroulement
	print("PARTIE | niveau %d ; quête %s ; étape %s ; or %d ; héros en %s, le fichier dit %s" % [_personnage().obtenir_niveau(), der.quete_en_cours().get("id", "aucune"),
		der.cle_de_l_etape() if not der.quete_en_cours().is_empty() else "-", int(_joueur_commun.inventaire.pieces), _arrondi(_joueur.global_position), lu["partie"].get("position")])
	print("PARTIE | %s | %d écart(s) en tout" % ["SANS ÉCART" if ecarts == 0 else "ÉCARTS", ecarts])
	quit(0)
	await create_timer(5.0).timeout


func _a_plat_dans(v: Variant, chemin: String, vers: Dictionary) -> void:
	if v is Dictionary:
		for k in v:
			_a_plat_dans(v[k], "%s/%s" % [chemin, k], vers)
	elif v is Array:
		for i in v.size():
			_a_plat_dans(v[i], "%s[%d]" % [chemin, i], vers)
	else:
		vers[chemin] = v
