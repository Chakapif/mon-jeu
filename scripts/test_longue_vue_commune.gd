extends "res://scripts/test_longue_vue_a_sa_place.gd"
## =============================================================================
## test_longue_vue_commune.gd — Celle du marchand : où l'avoir, sa place, et la divine gardée
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_commune.gd
## Regarder dedans, le jeu figé, le zoom et le vol : test_longue_vue_commune_visee.gd.

const Butin := preload("res://scripts/butin.gd")
const Larcin := preload("res://scripts/larcin.gd")
const COMMUNE := "longue_vue_commune"
const GASPARD := "pnj_marchand"
const DONNEES := "res://scripts/bdd/data/"

var _rng := RandomNumberGenerator.new()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_longue_vue_commune.cfg"
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)
	_rng.seed = 7
	await _tester_marchand()
	_tester_jamais_perdue()
	_tester_butin()
	await _tester_une_a_la_fois()
	await _tester_commande()
	await _tester_la_sienne_reste_divine()
	await _tester_ailleurs()
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _visite() -> Marchand:
	_joueur.marchand.renouveler_si_besoin(_joueur.quetes, _rng, 20)
	return _joueur.marchand


func _nombre(cle: String) -> int:
	return _joueur.inventaire.compter(cle) + int(_porte(VUE) == cle) + int(_porte("arme") == cle) + _auto.coffre.compter(cle)


func _tester_marchand() -> void:
	print("\n-- Chez Gaspard --")
	await _rouvrir({"version": 5, "compte": {}})
	var sac: Inventaire = _joueur.inventaire
	var marchand := _visite()
	_verifier(marchand.articles_de(GASPARD).get(COMMUNE, 0) == 1 and not marchand.stock.has(VUE), "il la vend, pas la divine")
	_verifier(Marchand.vendeur_de(COMMUNE) == GASPARD, "lui, et pas les deux autres marchands")
	var prix := Marchand.prix_achat(COMMUNE)
	sac.pieces = prix * 3
	_verifier(marchand.acheter(COMMUNE, sac) == "" and sac.compter(COMMUNE) == 1 and sac.pieces == prix * 2, "achetée %d cuivre" % prix)
	_verifier(marchand.stock[COMMUNE] == 1 and marchand.acheter(COMMUNE, sac) == "" and marchand.stock[COMMUNE] == 1, "encore en vente, même deux achats de suite")
	_verifier(marchand.vendre(COMMUNE, sac) == "" and marchand.vendre(COMMUNE, sac) == "" and sac.compter(COMMUNE) == 0, "on peut les lui revendre, la dernière aussi")
	_verifier(sac.pieces < prix * 3, "jamais plus cher qu'à l'achat")
	_visite()
	_verifier(marchand.stock[COMMUNE] == 1 and marchand.stock.keys().filter(func(c: String) -> bool: return c.begins_with(COMMUNE)).size() == 1,
		"visite d'après : une seule ligne, en vente")
	await _rouvrir()
	marchand = _visite()
	_verifier(marchand.stock.get(COMMUNE) == 1, "partie reprise : toujours en vente")
	marchand.edition = 0
	_verifier(_visite().stock.get(COMMUNE) == 1, "nouveau stock : aussi")


func _tester_jamais_perdue() -> void:
	print("\n-- La divine ne part pas --")
	var sac: Inventaire = _joueur.inventaire
	sac.vider()
	sac.ajouter(VUE)
	sac.ajouter(COMMUNE)
	_verifier(_joueur.marchand.vendre(VUE, sac) != "" and sac.compter(VUE) == 1, "aucun marchand ne la prend, même avec l'autre au sac")
	_verifier(Marchand.a_vendre(sac).is_empty() and Marchand.blancs_a_vendre(sac, []).is_empty(), "« Tout vendre » laisse les deux")
	_verifier(Larcin.le_plus_cher(_joueur, "commun") == "", "le gobelin voleur ne prend ni l'une ni l'autre")


func _tester_butin() -> void:
	print("\n-- Aucun butin ne la contient --")
	var trouvees: Array = []
	var lus := 0
	for sous: String in ["", "essai/", "jeanzantest/"]:
		for fichier in DirAccess.get_files_at(DONNEES + sous):
			if fichier.get_extension() != "json":
				continue
			lus += 1
			if FileAccess.get_file_as_string(DONNEES + sous + fichier).contains('"%s"' % COMMUNE):
				trouvees.append(sous + fichier)
	trouvees.sort()
	# Sa fiche, son modèle, ce qu'elle permet, son système, sa commande et le marchand.
	_verifier(trouvees == ["chat_lisible.json", "essai/systemes.json", "jeanzantest/systemes.json", "longue_vue.json", "marchand.json",
		"objets.json", "objets_realistes.json", "systemes.json"], "%d fichiers lus, elle n'est que dans %s" % [lus, trouvees])
	_verifier(Butin.lignes(Butin.EQUIPEMENTS).all(func(l: Dictionary) -> bool: return not l["objet"] in [VUE, COMMUNE]),
		"ni l'une ni l'autre dans la liste de tout l'équipement")


func _tester_une_a_la_fois() -> void:
	print("\n-- Une à la fois --")
	await _rouvrir(_partie({VUE: 1, COMMUNE: 1, "epee:rare:20": 1}))
	_joueur.equiper("arme", _ici("epee:rare:20"))
	_joueur.equiper(VUE, VUE)
	_joueur.tenir_la_longue_vue(true)
	await _images()
	_hud.objet_utilise.emit(COMMUNE)
	await _images()
	_verifier(_porte(VUE) == COMMUNE and _joueur.inventaire.possede(VUE) and _porte("arme") == _ici("epee:rare:20"), "elle prend la place, la divine revient au sac")
	_verifier(_joueur.longue_vue_en_main and not _scene.get_node("Player/VolMJ").permis, "échangées : la nouvelle est en main, sans le vol")
	_hud.bouton_profil.pressed.emit()
	await _images()
	var bulle: String = _hud.panneau_equipement.find_child(VUE, true, false).get_child(0).tooltip_text
	_verifier("regarder" in bulle and not "voler" in bulle, "sa bulle ne parle pas de voler")
	_hud._fermer_tous_les_panneaux()
	_joueur.tenir_la_longue_vue(false)
	await _touche_v(true)
	await _touche_v(false)
	_verifier(_joueur.longue_vue_en_main, "V : en main")
	var tenue: Node = _scene.get_node("Player/Knight").find_child("Equipement_longue_vue", true, false)
	_verifier(tenue != null and tenue.get_child(0).scene_file_path.get_file() == "longue_vue_commune.glb", "son modèle est dans la main")
	await _touche_v(true)
	await _touche_v(false)
	_verifier(not _joueur.longue_vue_en_main, "V de nouveau : l'arme revient")
	await _lever_la_protection()
	_joueur.tenir_la_longue_vue(true)
	_joueur.personnage.modifier_pv(-5)
	await _images()
	_verifier(not _joueur.longue_vue_en_main and _porte(VUE) == COMMUNE
		and load("res://scripts/gestes_longue_vue.gd").new(self, _verifier).il_est_dit("Un coup reçu"), "un coup reçu la fait lâcher, le chat le dit, elle reste à sa place")
	_auto.sauvegarder(Vector3.ZERO, _joueur)
	await _rouvrir()
	_verifier(_porte(VUE) == COMMUNE and _nombre(VUE) == 1 and _nombre(COMMUNE) == 1, "partie reprise : elle à sa place, la divine au sac")
	_hud.objet_utilise.emit(VUE)
	await _images()
	_verifier(_porte(VUE) == VUE and _joueur.inventaire.possede(COMMUNE), "et l'inverse")


func _tester_commande() -> void:
	print("\n-- /longue_vue_commune --")
	await _rouvrir(_partie({VUE: 1}))
	_joueur.equiper(VUE, VUE)
	var terminal := get_first_node_in_group("terminal")
	var dit: String = terminal._donner_la_longue_vue_commune([])
	_verifier(_porte(VUE) == COMMUNE and _nombre(COMMUNE) == 1 and _joueur.inventaire.compter(VUE) == 1, "« %s »" % dit)
	terminal._donner_la_longue_vue_commune([])
	_verifier(_nombre(COMMUNE) == 1, "deux fois : une seule")


## Ce que le joueur avait avant qu'il y en ait deux.
func _tester_la_sienne_reste_divine() -> void:
	print("\n-- La sienne reste la divine --")
	var au_sac := _partie({VUE: 1})
	var en_main := _partie({"epee:rare:20": 1}, {"arme": VUE})
	en_main["partie"]["joueur"]["personnage"]["arme_rangee"] = "epee:rare:20"
	var a_sa_place := _partie({VUE: 1})
	a_sa_place["partie"]["joueur"]["longue_vue_a_sa_place"] = true  # comme l'écrivait la version à une seule
	for cas: Array in [["au sac", au_sac, false], ["dans l'ancienne main", en_main, true], ["à sa place", a_sa_place, true]]:
		await _rouvrir(cas[1])
		_verifier(_nombre(VUE) == 1 and _nombre(COMMUNE) == 0 and (_porte(VUE) == VUE) == cas[2], "%s : la divine, une seule" % cas[0])
		await _rouvrir()
		_verifier(_nombre(VUE) == 1 and _nombre(COMMUNE) == 0 and (_porte(VUE) == VUE) == cas[2], "%s, enregistrée et reprise : pareil" % cas[0])
	await _rouvrir(_partie({VUE: 1}))
	_joueur.inventaire.retirer(VUE)
	_auto.coffre.ajouter(VUE)
	await _rouvrir()
	_verifier(_auto.coffre.compter(VUE) == 1 and _nombre(VUE) == 1 and _nombre(COMMUNE) == 0, "au coffre personnel : la divine, une seule")
	_auto.coffre.retirer(VUE)
	await _rouvrir(_partie({COMMUNE: 1}))
	_verifier(_nombre(VUE) == 1 and _nombre(COMMUNE) == 1, "la commune ne remplace pas une divine perdue : elle revient")


func _tester_ailleurs() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		print("\n-- %s : rien ne change --" % Cartes.CARTES[carte]["nom"])
		var partie := _partie({"epee:rare": 1})
		await _rouvrir(partie, carte)
		var marchand := _visite()
		_verifier(not marchand.stock.has(COMMUNE), "pas en vente")
		marchand.stock[COMMUNE] = 1
		_verifier(not _visite().stock.has(COMMUNE), "même si la partie vient de la carte d'essai")
