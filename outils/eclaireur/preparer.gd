extends "res://outils/pilote_alpha.gd"
## Un héros préparé pour l'éclaireur du pilote : niveau 60, tout en épique, talents placés.
##   godot --headless --path . -s res://outils/eclaireur/preparer.gd
## Écrit la partie d'où part l'éclaireur. Ce n'est pas une preuve : le héros ne part pas de zéro.

const Heros := preload("res://outils/films/heros_film.gd")
const DEPART := "res://outils/eclaireur/depart.json"
const SAC := {"grande_potion_vie": 20, "grande_potion_mana": 20, "ragout": 20}

## Les branches, dans l'ordre. Un talent qui donne un sort n'est pris que s'il reste une case dans la
## barre : au-delà de six, le jeu montre en permanence l'encart « À ranger dans la barre ».
const BRANCHES := ["elfe", "tous", "guerrier", "mage"]
const CASES := 6


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur_commun = root.get_node("Joueur")
	_auto.chemin_carnet = "user://eclaireur_manches.cfg"
	_auto._automatique = true
	_auto._autre_chemin = PARTIE
	_auto.chemin = PARTIE
	await _ouvrir_la_carte()
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("quete=") and int(mot.substr(6)) > 1:
			# Seule commande de l'éclaireur, dite au journal ; avant l'équipement : elle met le niveau de la fiche.
			print("[éclaireur] COMMANDE /histoire %s -> %s" % [mot.substr(6), _commande("/histoire %d" % int(mot.substr(6)))])
			await _attendre(3.0)
	Heros.preparer(_joueur_commun, 60, "epique", ["arbalete"] + Heros.TENUE)
	for id: String in SAC:
		_joueur_commun.inventaire.ajouter(id, SAC[id])
	var talents = _joueur_commun.talents
	var sorts = _joueur_commun.personnage.sorts
	for tour in 4:  # un talent en ouvre d'autres
		for nom: String in BRANCHES:
			for t: Dictionary in talents.talents(nom):
				var id := str(t["id"])
				if talents.points_restants() > 0 and talents.refus(id) == "" \
						and (str(t.get("debloque", "")) == "" or sorts.obtenir_sorts_connus().size() < CASES):
					talents.mettre(id)
	print("talents : sorts connus : %s" % ", ".join(PackedStringArray(sorts.obtenir_sorts_connus().map(func(x) -> String: return x.id))))
	print("talents : %d points mis, %d restants" % [talents.points_mis(), talents.points_restants()])
	_joueur_commun.personnage.restaurer_tout()
	_auto.demander_sauvegarde()
	await _attendre(1.0)
	var lu := FileAccess.get_file_as_string(PARTIE)
	var f := FileAccess.open(DEPART, FileAccess.WRITE)
	f.store_string(lu)
	f.close()
	var niveau: int = _joueur_commun.personnage.obtenir_niveau()
	print("%s partie de l'éclaireur : niveau %d, %d octets" % ["[OK]" if niveau == 60 and lu.length() > 100 else "[ECHEC]", niveau, lu.length()])
	quit(0 if niveau == 60 and lu.length() > 100 else 1)
