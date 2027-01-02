extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_services_apres_reouverture.gd — Un marchand mort dans l'histoire, le jeu fermé puis rouvert
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_services_apres_reouverture.gd
## Thibault mort à la quête 10, Gaspard et Roland à la 11, Mélusine partie à la 14. Après chacune, la
## partie s'écrit et un autre Godot la rouvre, comme un joueur qui revient : dans le même programme,
## ce que l'histoire a posé reste en vie et cacherait le défaut. Tout ce que le marché vend se trouve
## encore chez quelqu'un, avant comme après. Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Butin := preload("res://scripts/butin.gd")
const APRES := ["10b", "12", "15", "18"]  # le début de l'id des fiches : rouvrir une fois la quête d'avant finie
const ROUVERTE := "rouverte"  # le second Godot : il rouvre la partie, écrit ce qu'il voit, et s'arrête
const VU := "user://test_services_apres_reouverture_vu.json"


func _lancer() -> void:
	_dragons_a_leur_heure = false
	if ROUVERTE in OS.get_cmdline_user_args():
		await _rouvrir()
		await _secondes(4.0)
		FileAccess.open(VU, FileAccess.WRITE).store_string(JSON.stringify(_etat()))
		quit(0)
		return
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _rouvrir()
	print("\n-- Partie neuve --")
	_verifier(_sans_vendeur().is_empty(), "tout se vend (sans vendeur : %s)" % [_sans_vendeur()])
	Histoire.ici(current_scene)._commande({"numero": "10"})
	await _secondes(1.0)
	for numero: String in APRES:
		await _jusqu_a(numero)
		await _fermer_et_comparer(numero)
	_verifier(_nb >= 1 + APRES.size() * 6, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	DirAccess.remove_absolute(VU)
	quit(1 if _echecs > 0 else 0)


func _d():
	return Histoire.ici(current_scene).deroulement


# Étape par étape, comme /histoire_passer : les scripts des étapes sont posés, la mémoire se remplit.
func _jusqu_a(numero: String) -> void:
	for i in 80:
		if str(_d().quete_en_cours().get("id", "")).get_slice("_", 0) == numero:
			break
		var etape: Dictionary = _d().etape_en_cours()
		if str(etape.get("choix", "")) == "thibault":
			_d().choisir("reste")  # les mercenaires refusés : il tient la brèche seul
		if _d().etape_en_cours().get("id", "") == etape.get("id", ""):
			_d().finir_etape(str(etape.get("id", "")))
		await physics_frame
	await _secondes(4.0)


func _fermer_et_comparer(numero: String) -> void:
	var memoire = root.get_node("Joueur").histoire
	var morts := ["thibault", "gaspard", "roland", "melusine", "maelle"].filter(func(q: String) -> bool: return memoire.est_mort(q))
	print("\n-- Avant la quête %s ; morts ou partis : %s --" % [numero, ", ".join(morts)])
	_verifier("thibault" in morts, "Thibault est mort")
	var avant := _etat()
	_juger("sans fermer le jeu", avant)
	await _quitter()
	DirAccess.remove_absolute(VU)
	OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "60", "--audio-driver", "Dummy",
		"--path", ProjectSettings.globalize_path("res://"), "-s", "res://scripts/test_services_apres_reouverture.gd", "--", ROUVERTE])
	await _rouvrir()
	var apres: Variant = JSON.parse_string(FileAccess.get_file_as_string(VU))
	_verifier(apres is Dictionary, "un autre Godot a rouvert la partie")
	if not apres is Dictionary:
		return
	_juger("le jeu rouvert", apres)
	_verifier(apres["gens"] == avant["gens"], "les mêmes gens : %s puis %s" % [avant["gens"], apres["gens"]])
	# Pour lire, pas pour juger : ce qui n'est pas reposé.
	for quoi: String in ["carte", "histoire"]:
		print("  %s, posé avant et plus après : %s" % [quoi, avant[quoi].filter(func(n: String) -> bool: return n not in apres[quoi])])


func _juger(quand: String, etat: Dictionary) -> void:
	_verifier(etat["sans_vendeur"].is_empty(), "%s, tout se vend (sans vendeur : %s)" % [quand, etat["sans_vendeur"]])
	_verifier(etat["etals_vides"].is_empty(), "%s, aucun étal ne s'ouvre vide (vides : %s)" % [quand, etat["etals_vides"]])


# Ceux à qui on peut acheter : les marchands vivants, et le mort dont un vivant reprend l'étal.
func _marchands_atteints() -> Array[String]:
	var ids: Array[String] = []
	var histoire := Histoire.ici(current_scene)
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if not (pnj as Node3D).is_visible_in_tree():
			continue
		if Catalogue.obtenir_pnj(str(pnj.id_pnj)).get("marchand", false):
			ids.append(str(pnj.id_pnj))
		for metier: Array in histoire.reprise(pnj).get("metiers", []):
			if metier[1] == "marchand" and str(metier[2].id_pnj) not in ids:
				ids.append(str(metier[2].id_pnj))
	return ids


# Ce que le marché a, ou peut avoir (chaque pièce, chaque sac), et que personne d'atteint ne vend.
func _sans_vendeur() -> Array[String]:
	var atteints := _marchands_atteints()
	var manquants: Array[String] = []
	for objet: Dictionary in Catalogue.lister_objets():
		var id := str(objet["id"])
		if not (Butin.a_un_niveau(id) or str(objet.get("vendeur", "")) != ""):
			continue
		if Marchand.vendeur_de(id) not in atteints:
			manquants.append(id)
	for cle: String in _joueur.marchand.stock:
		if int(_joueur.marchand.stock[cle]) > 0 and Marchand.vendeur_de(cle) not in atteints:
			manquants.append(cle)
	return manquants


func _etat() -> Dictionary:
	# Le stock se tire à la première visite (fenetre_marchand.gd).
	_joueur.marchand.renouveler_si_besoin(_joueur.quetes, RandomNumberGenerator.new(), _joueur.personnage.obtenir_niveau())
	var gens: Array[String] = []
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if (pnj as Node3D).is_visible_in_tree():
			gens.append(str(pnj.id_pnj))
	gens.sort()
	var noms := func(ou: Node) -> Array: return ou.get_children().map(
		func(n: Node) -> String: return str(n.name).rstrip("0123456789@")) if ou != null else []
	return {"gens": gens, "sans_vendeur": _sans_vendeur(),
		"etals_vides": _marchands_atteints().filter(func(id: String) -> bool: return _joueur.marchand.articles_de(id).is_empty()),
		"carte": noms.call(current_scene), "histoire": noms.call(Histoire.ici(current_scene))}
