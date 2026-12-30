extends "res://scripts/test_coffre_jeanzantest.gd"
## =============================================================================
## test_coffre_d_essai.gd — Le coffre du donjon plein de tout, dans les essais seulement
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coffre_d_essai.gd
## À lancer aussi avec « -- --coffre-d-essai », l'argument du lanceur d'essai.
## La carte, la souris et la fermeture du jeu viennent de test_coffre_jeanzantest.gd.

const Butin := preload("res://scripts/butin.gd")
const CoffreDEssai := preload("res://scripts/coffre_d_essai.gd")
const FenetreCoffre := preload("res://scripts/fenetre_coffre.gd")
const ARGUMENT := "--coffre-d-essai"
const ARC := "arc:legendaire"
const DEPART := "dague_rouillee"  # on commence avec : elle n'existe qu'en blanc

var _raretes: Array


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	root.size = Vector2i(1280, 720)
	_auto.chemin_carnet = "user://test_jz_coffre_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	_verifier(CoffreDEssai.demande == OS.get_cmdline_user_args().has(ARGUMENT), "allumé par « %s », éteint sans lui (%s)" % [ARGUMENT, CoffreDEssai.demande])

	await _sans_l_argument()
	CoffreDEssai.demande = true
	await _relancer()
	await _ouvrir_le_coffre()
	_tout_y_est()
	_bien_range()
	await _prendre_et_rouvrir()
	_le_vrai_coffre_n_a_rien_vu("après l'essai")
	CoffreDEssai.demande = false
	await _la_partie_rouverte()
	_les_autres_cartes()

	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _sans_l_argument() -> void:
	print("\n-- Sans l'argument : le vrai coffre --")
	CoffreDEssai.demande = false
	await _ouvrir()
	_joueur.inventaire.ajouter(ARME)
	await _ouvrir_le_coffre()
	await _clic_droit(_case(_fenetre.grille_sac, ARME))
	_verifier(_montres() == {ARME: 1} and _auto.coffre.vers_dictionnaire() == {ARME: 1}, "il ne contient que ce qu'on y range %s" % [_montres()])


# Ce que montre la partie gauche de la fenêtre, clé -> quantité.
func _montres() -> Dictionary:
	var vus := {}
	for case: Control in _fenetre.grille_coffre.get_children():
		if case.cle != "":
			vus[case.cle] = int(vus.get(case.cle, 0)) + 1
	return vus


# Tout ce que les tables de Jeanzantest peuvent donner, dans chaque couleur possible.
func _attendus() -> Dictionary:
	var ids := {DEPART: true}
	for liste in ["armures", "boss", "potions"]:
		for ligne: Dictionary in Butin.lignes(liste):
			ids[ligne["objet"]] = true
	for ligne: Dictionary in Catalogue.reglages_marchand()["stock"]:
		ids[ligne["objet"]] = true
	for id: String in Catalogue.reglages_coffres()["armes_legendaires"] + Styles.reglages()["tenues"].keys() \
			+ Styles.reglages()["arme_du_style"].values():
		ids[id] = true
	var cles := {}
	for id: String in ids:
		if id == DEPART or Catalogue.obtenir_objet(id)["emplacement"] == "":
			cles[id] = true
		else:
			for rarete: String in _raretes:
				cles[Butin.cle(id, rarete)] = true
	return cles


func _tout_y_est() -> void:
	print("\n-- Tous les objets, dans toutes les couleurs --")
	_raretes = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	_verifier(_raretes == ["commun", "peu_commun", "rare", "epique", "legendaire"], "cinq couleurs %s" % [_raretes])
	var attendus := _attendus()
	var vus := _montres()
	var manquent := attendus.keys().filter(func(cle: String) -> bool: return not vus.has(cle))
	var en_trop := vus.keys().filter(func(cle: String) -> bool: return not attendus.has(cle) or vus[cle] > 1)
	_verifier(attendus.size() == 83, "16 pièces d'équipement en cinq couleurs, la dague rouillée et deux potions (%d)" % attendus.size())
	_verifier(manquent.is_empty(), "rien ne manque %s" % [manquent])
	_verifier(en_trop.is_empty(), "rien en trop ni en double %s" % [en_trop])
	var coffre: Inventaire = _fenetre._coffre
	_verifier(coffre.nombre_de_cases() >= coffre.cases().size() and coffre.places_prises() == attendus.size(),
		"assez de cases : %d pour %d objets" % [coffre.nombre_de_cases(), attendus.size()])
	_verifier("essai" in _fenetre.titre_coffre.text, "la fenêtre dit que c'est un coffre d'essai (« %s »)" % _fenetre.titre_coffre.text)


# Une colonne par objet, une ligne par couleur, et chaque place d'un seul tenant.
func _bien_range() -> void:
	print("\n-- Rangés par place, puis par couleur --")
	var colonnes: int = _fenetre.grille_coffre.columns
	var cles: Array = _fenetre.grille_coffre.get_children().map(func(c: Control) -> String: return c.cle)
	var mal_ranges := []
	var rayons := {}  # place -> Rect2i qui l'entoure
	for rang in cles.size():
		var objet := Catalogue.obtenir_objet(cles[rang])
		if objet.is_empty():
			continue
		var couleur := _raretes.find(objet["rarete"])
		if objet["emplacement"] != "" and cles[rang] != DEPART and couleur + 1 < _raretes.size():
			var dessous: String = cles[rang + colonnes] if rang + colonnes < cles.size() else ""
			if dessous != Butin.cle(cles[rang].get_slice(":", 0), _raretes[couleur + 1]):
				mal_ranges.append(cles[rang])
		var ici := Rect2i(rang % colonnes, rang / colonnes, 1, 1)
		rayons[objet["emplacement"]] = rayons.get(objet["emplacement"], ici).merge(ici)
	_verifier(mal_ranges.is_empty(), "sous chaque objet, le même dans la couleur au-dessus %s" % [mal_ranges])
	var melanges := []
	for une: String in rayons:
		for autre: String in rayons:
			if une < autre and rayons[une].intersects(rayons[autre]):
				melanges.append([une, autre])
	_verifier(rayons.size() == 5 and melanges.is_empty(), "casques, torses, armes, mains gauches et potions chacun dans son coin %s" % [melanges])
	var lignes: int = ceili(_fenetre._coffre.cases().size() / float(colonnes))
	_verifier(lignes <= FenetreCoffre.LIGNES_VISIBLES, "tout se voit sans faire défiler (%d lignes)" % lignes)


func _prendre_et_rouvrir() -> void:
	print("\n-- Prendre, essayer, rouvrir --")
	var plein := _montres()
	var gauche: Control = _fenetre.grille_coffre
	await _clic_droit(_case(gauche, ARC))
	_verifier(_joueur.inventaire.compter(ARC) == 1 and not _montres().has(ARC), "clic droit : l'arc orange passe dans le sac")
	await _glisser(_case(gauche, "cape_elfe:epique"), _fenetre.grille_sac.get_child(10))
	_verifier(_joueur.inventaire.compter("cape_elfe:epique") == 1, "la cape violette glissée aussi")
	_joueur.equiper("arme", ARC)
	_joueur.equiper("torse", "cape_elfe:epique")
	await _images()
	_verifier(_joueur.personnage.equipement.obtenir("arme") == ARC and _joueur.personnage.equipement.obtenir("torse") == "cape_elfe:epique", "ils se portent")
	_joueur.inventaire.ajouter("hache:rare")
	await _images()
	await _clic_droit(_case(_fenetre.grille_sac, "hache:rare"))
	_verifier(_joueur.inventaire.compter("hache:rare") == 0, "on y vide aussi son sac")
	_le_vrai_coffre_n_a_rien_vu("pendant l'essai")
	await _touche(KEY_F)
	_verifier(not _fenetre.est_ouverte(), "F le ferme")
	await _ouvrir_le_coffre()
	_verifier(_montres() == plein, "rouvert : plein de nouveau, chaque objet une seule fois")
	_verifier(_joueur.personnage.equipement.obtenir("arme") == ARC, "ce qu'on porte reste porté")


func _le_vrai_coffre_n_a_rien_vu(quand: String) -> void:
	_auto.conclure()
	var ecrites: Array = _lire()["compte"].get("coffre", [])
	_verifier(_auto.coffre.vers_dictionnaire() == {ARME: 1} and ecrites.size() == 1 and ecrites[0]["cle"] == ARME,
		"%s : le vrai coffre n'a rien vu, en mémoire et dans le fichier %s" % [quand, ecrites])


func _la_partie_rouverte() -> void:
	print("\n-- La partie rouverte sans l'argument --")
	await _relancer()
	await _ouvrir_le_coffre()
	_verifier(_fenetre._coffre == _auto.coffre and _montres() == {ARME: 1}, "le vrai coffre, avec ce qu'il contenait %s" % [_montres()])
	_verifier(not "essai" in _fenetre.titre_coffre.text, "et son nom d'avant (« %s »)" % _fenetre.titre_coffre.text)


func _les_autres_cartes() -> void:
	print("\n-- Les autres cartes --")
	CoffreDEssai.demande = true
	var ici := CoffreDEssai.actif()
	Catalogue.choisir_reglages("essai")
	var ailleurs := CoffreDEssai.actif()
	Catalogue.choisir_reglages("essai+jeanzantest")
	_verifier(ici and not ailleurs, "même avec l'argument, la carte d'essai garde son coffre")
	CoffreDEssai.demande = false
