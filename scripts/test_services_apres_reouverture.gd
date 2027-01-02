extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_services_apres_reouverture.gd — Un marchand mort dans l'histoire, le jeu fermé puis rouvert
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_services_apres_reouverture.gd
## Thibault mort à la quête 10, Gaspard et Roland à la 11, Mélusine partie à la 14, Maëlle à la 18.
## Après chacune : la partie s'écrit, le jeu se ferme, puis la rouvre, par le vrai fichier. Tout ce
## que le marché vend se trouve encore chez quelqu'un de vivant, avant comme après, et la carte
## rouverte montre les mêmes gens et les mêmes rayons. Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Butin := preload("res://scripts/butin.gd")
const APRES := ["10b", "12", "15", "18"]  # le début de l'id des fiches ; rouvrir une fois la quête d'avant finie

var _lignes: Array[String] = []


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	await _rouvrir()
	print("\n-- Partie neuve --")
	_verifier(_sans_vendeur().is_empty(), "tout se vend (sans vendeur : %s)" % [_sans_vendeur()])
	Histoire.ici(current_scene)._commande({"numero": "10"})
	await _secondes(1.0)
	for numero: String in APRES:
		await _jusqu_a(numero)
		await _fermer_et_comparer(numero)
	_verifier(_nb >= 1 + APRES.size() * 5, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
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
	var avant := _sans_vendeur()
	_verifier(avant.is_empty(), "sans fermer le jeu, tout se vend (sans vendeur : %s)" % [avant])
	var etat := _etat()
	await _quitter()
	_lignes.clear()
	await _rouvrir()
	await _secondes(4.0)
	var apres := _sans_vendeur()
	_verifier(apres.is_empty(), "le jeu rouvert, tout se vend (sans vendeur : %s)" % [apres])
	var la := _etat()
	_verifier(la["rayons"] == etat["rayons"], "les mêmes rayons qu'avant de fermer : %s puis %s" % [etat["rayons"], la["rayons"]])
	_verifier(la["gens"] == etat["gens"], "les mêmes gens : %s puis %s" % [etat["gens"], la["gens"]])
	# Pour lire, pas pour juger : ce qui n'est pas reposé.
	print("  posé avant, plus après : %s" % [etat["noeuds"].filter(func(n: String) -> bool: return n not in la["noeuds"])])
	print("  sous l'histoire avant, plus après : %s" % [etat["histoire"].filter(func(n: String) -> bool: return n not in la["histoire"])])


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
	var gens: Array[String] = []
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if (pnj as Node3D).is_visible_in_tree():
			gens.append(str(pnj.id_pnj))
	gens.sort()
	var noms := func(ou: Node) -> Array: return ou.get_children().map(
		func(n: Node) -> String: return str(n.name).rstrip("0123456789@")) if ou != null else []
	return {"gens": gens, "rayons": Catalogue.reglages_marchand().get("rayons", {}).duplicate(true),
		"noeuds": noms.call(current_scene), "histoire": noms.call(Histoire.ici(current_scene))}
