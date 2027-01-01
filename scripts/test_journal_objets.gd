extends SceneTree
## =============================================================================
## test_journal_objets.gd — Chaque objet obtenu laisse une ligne au journal
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_journal_objets.gd
## Écoute ce que le jeu écrit pendant qu'on fouille, ouvre, achète et meurt.

const Cartes := preload("res://scripts/cartes.gd")
const Butin := preload("res://scripts/butin.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const SORTES := ["objet", "objet jeté", "objet rangé", "équipement perdu"]
const FIN := ", niveau %d, position \\(-?\\d+, -?\\d+, -?\\d+\\)$"


class Oreille extends Logger:
	var lignes: PackedStringArray = []

	func _log_message(message: String, _erreur: bool) -> void:
		if message.begins_with("[partie]") and SORTES.any(func(s: String) -> bool: return message.contains(" %s : " % s)):
			lignes.append(message.strip_edges())


var _echecs := 0
var _oreille := Oreille.new()
var _joueur: Node
var _corps: CharacterBody3D
var _butin: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _aller(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(20)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_corps = current_scene.get_node("Player")
	_butin = current_scene.get_node("ButinJoueur")


# Les lignes écrites depuis la dernière fois, contre celles attendues (sans
# l'heure ni la fin, les mêmes partout).
func _attendre_lignes(attendues: Array, quoi: String) -> void:
	var niveau: int = _joueur.personnage.obtenir_niveau()
	_comparer(attendues, quoi, FIN % niveau)


func _comparer(attendues: Array, quoi: String, fin: String) -> void:
	var lues := _oreille.lignes.duplicate()
	_oreille.lignes.clear()
	var juste := lues.size() == attendues.size()
	for i in mini(lues.size(), attendues.size()):
		var motif := RegEx.create_from_string("^\\[partie\\] \\d\\d:\\d\\d:\\d\\d " + _brut(attendues[i]) + fin)
		juste = juste and motif.search(lues[i]) != null
	_verifier(juste, "%s : %s" % [quoi, "aucune ligne" if lues.is_empty() else " | ".join(lues)])


# Le texte tel quel dans une expression régulière.
func _brut(texte: String) -> String:
	for signe in ["(", ")", "+", "."]:
		texte = texte.replace(signe, "\\" + signe)
	return texte


func _fouiller(corps: Node3D, contenu: Dictionary) -> void:
	corps.butin = contenu
	_corps.global_position = corps.global_position + Vector3(0.0, 0.2, 1.0)
	_butin.fouiller(corps)


func _un_mort() -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = _corps.global_position + Vector3(0.0, 0.0, 1.0)
	ennemi.subir_degats(999999)
	await _images(2)
	return ennemi


func _lancer() -> void:
	OS.add_logger(_oreille)
	_joueur = root.get_node("Joueur")
	print("\n-- Carte de jeu --")
	await _aller("jeu")
	_fouiller(await _un_mort(), {"id": "potion_vie", "rarete": "commun", "quantite": 2})
	_attendre_lignes(["objet : Potion de vie, 2, corps de Squelette guerrier"], "un corps")
	await _au_marche()

	print("\n-- Carte d'essai --")
	await _aller("essai")
	_oreille.lignes.clear()
	_joueur.personnage.definir_niveau(7)
	var coffre: Node3D = current_scene.find_child("CoffreChateau", true, false)
	_fouiller(coffre, {"id": "arc", "rarete": "legendaire", "quantite": 1})
	_attendre_lignes(["objet : Arc (légendaire), 1, coffre CoffreChateau"], "un coffre")
	_fouiller(coffre, {"id": Butin.LINGOT, "rarete": "commun", "quantite": 240})
	_attendre_lignes(["objet : Lingot d'or, 2 argent 40 cuivre, coffre CoffreChateau"], "un lingot")
	_fouiller(await _un_mort(), {"id": Butin.MONNAIE, "rarete": "commun", "quantite": 125})
	_attendre_lignes(["objet : Pièces, 1 argent 25 cuivre, corps de Squelette guerrier"], "des pièces")
	_joueur.inventaire.ajouter("dague", 60)
	_fouiller(coffre, {"id": "epee", "rarete": "rare", "quantite": 1})
	_attendre_lignes([], "sac plein, rien de pris")
	_joueur.inventaire.retirer("dague", 60)
	for metier in [["buche", "Bûche", "arbre coupé"], ["pierre", "Pierre", "rocher miné"]]:
		for noeud in get_nodes_in_group("metiers"):
			if noeud.ressource == metier[0]:
				noeud._donner(2)
		_attendre_lignes(["objet : %s, 2, %s" % [metier[1], metier[2]]], metier[1])
	current_scene.get_node("Essais/PanneauF1").pieces()
	_attendre_lignes(["objet : Pièces, 1 or, panneau d'essai F1"], "F1")
	var boss := get_first_node_in_group("boss")
	CorpsBoss.recompenser(boss, boss.personnage.obtenir_nom(), boss.reglages["butin"]["argent"], boss.tirage)
	_verifier(_oreille.lignes.size() == 1 and _oreille.lignes[0].contains(", victoire contre %s, niveau" % boss.personnage.obtenir_nom()),
		"la bourse d'un boss : %s" % [_oreille.lignes])
	_oreille.lignes.clear()

	await _sur_jeanzantest()
	await _jeter_et_ranger()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _au_marche() -> void:
	var boutique: Node = current_scene.get_node("Boutique")
	var gaspard: Node3D = current_scene.get_node("Pnjs/Gaspard")
	_corps.global_position = gaspard.global_position + Vector3(1.5, 0.2, 0.0)
	boutique.ouvrir(gaspard)
	_joueur.marchand.stock = {"epee:rare": 1}
	_joueur.inventaire.pieces = 0
	boutique._acheter("epee:rare")
	_attendre_lignes([], "achat refusé")
	_joueur.inventaire.pieces = 100000
	boutique._acheter("epee:rare")
	_attendre_lignes(["objet : Épée (rare), 1, achat à Gaspard le marchand pour "
		+ Butin.texte_monnaie(Marchand.prix_achat("epee:rare"))], "un achat")
	boutique._vendre("epee:rare")
	_attendre_lignes(["objet : Épée (rare), 1, vente à Gaspard le marchand pour "
		+ Butin.texte_monnaie(Marchand.prix_rachat("epee:rare"))], "une vente")
	_joueur.marchand.rachats = [{"cle": "potion_vie", "quantite": 3, "prix": 12}]
	boutique._rafraichir()
	boutique._reprendre("potion_vie", 0)
	_attendre_lignes(["objet : Potion de vie, 3, rachat à Gaspard le marchand pour 12 cuivre"], "un rachat")
	boutique.fermer()


func _sur_jeanzantest() -> void:
	print("\n-- Jeanzantest --")
	_oreille.lignes.clear()
	await _aller("jeanzantest")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	# La carte n'a pas encore de héros à situer quand il reçoit sa première arme.
	_comparer(["objet : Dague rouillée (commun), 1, arme de départ"], "une partie neuve", ", niveau 1$")
	_fouiller(await _un_mort(), {"id": "cape_elfe", "rarete": "rare", "quantite": 1, "avec": ["arc"]})
	_attendre_lignes(["objet : Cape d'elfe (rare), 1, corps de Squelette guerrier",
		"objet : Arc (commun), 1, corps de Squelette guerrier"], "une tenue et son arme")

	var maelle: Node = current_scene.get_node("RecompenseQuete")
	var arme: String = maelle.donner_une_arme()
	var objet := Catalogue.obtenir_objet(arme)
	var lignes := _oreille.lignes.duplicate()
	_verifier(lignes.size() >= 1 and lignes[0].contains("objet : %s (%s), 1, cadeau de Luthien" % [objet["nom"],
		str(Catalogue.obtenir_rarete(objet["rarete"])["nom"]).to_lower()]), "le cadeau de Luthien : %s" % [lignes])
	_oreille.lignes.clear()
	maelle._choisir(0)
	_attendre_lignes(["objet : Pièces, 25 argent, cadeau de Luthien"], "son or")

	_joueur.reinitialiser()
	_joueur.donner_le_depart()
	await _images(3)
	_oreille.lignes.clear()
	var style := func(mots: String) -> void:
		preload("res://scripts/commandes_terminal.gd").executer("/style " + mots)
	style.call("guerrier rare")
	_attendre_lignes(["objet : Cuirasse de chevalier (rare), 1, commande d'essai /style", "objet : Casque (rare), 1, commande d'essai /style",
		"objet : Épée (rare), 1, commande d'essai /style", "objet : Écu (rare), 1, commande d'essai /style"], "/style")
	style.call("guerrier rare")
	_attendre_lignes([], "/style une seconde fois : rien de neuf")

	print("\n-- La mort --")
	_joueur.inventaire.ajouter("potion_vie", 4)
	_joueur.personnage.definir_niveau(4)
	_corps.global_position = Vector3(-110.0, 0.5, 60.0)
	await _images(10)
	_joueur.personnage.definir_pv(0)
	for i in 900:
		await physics_frame
		_passer_l_ecran_de_fin()
		if _joueur.personnage.est_vivant() and _joueur.personnage.obtenir_niveau() == 1:
			break
	await _images(5)
	var perdu := _oreille.lignes.duplicate()
	_verifier(perdu.size() == 2 and perdu[0].contains("équipement perdu : ") and perdu[0].contains("Cuirasse de chevalier (rare), 1")
		and perdu[0].contains("Casque (rare), 1") and perdu[0].contains("Épée (rare), 1") and perdu[0].contains("Dague rouillée (commun), 1")
		and not perdu[0].contains("Potion"), "une seule ligne pour tout l'équipement, sans les potions : %s" % [perdu.slice(0, 1)])
	_verifier(perdu.size() == 2 and perdu[0].contains(", mort, niveau 4, position (-110, ") and perdu[0].ends_with(", 60)"),
		"avec le niveau et l'endroit de la mort, pas ceux du retour")
	_verifier(perdu.size() == 2 and perdu[1].contains("objet : Dague rouillée (commun), 1, arme de départ, niveau 1"), "puis l'arme rendue")


# Ce qui sort du sac et y revient : rien ne disparaît sans une ligne.
func _jeter_et_ranger() -> void:
	print("\n-- Jeter, ranger au coffre, reprendre --")
	_joueur.inventaire.ajouter("epee:rare")
	_corps.global_position = Vector3(-110.0, 0.5, 60.0)
	_corps.velocity = Vector3.ZERO
	await _images(30)
	_oreille.lignes.clear()
	var sol: Node = current_scene.get_node("Essais/ObjetsAuSol")
	var rang: int = _joueur.inventaire.cases().find_custom(func(c: Dictionary) -> bool: return c.get("cle") == "epee:rare")
	_verifier(sol.jeter(rang, "epee:rare"), "une épée jetée")
	_attendre_lignes(["objet jeté : Épée (rare), 1, au sol"], "jetée")
	await _images(90)
	for objet in sol._corps_marques():
		sol.fouiller(objet)
	_attendre_lignes(["objet : Épée (rare), 1, repris au sol"], "reprise")

	var coffre: Node3D = current_scene.get_node("Essais/CoffrePersonnel")
	_corps.global_position = coffre.global_transform * Vector3(0.0, 0.2, 3.0)
	await _images(10)
	coffre.fenetre.ouvrir()
	var sac: Inventaire = _joueur.inventaire
	var rangement: Inventaire = root.get_node("Sauvegarde").coffre
	rang = sac.cases().find_custom(func(c: Dictionary) -> bool: return c.get("cle") == "epee:rare")
	sac.envoyer(rang, rangement)
	_attendre_lignes(["objet rangé : Épée (rare), 1, coffre personnel"], "au coffre")
	rangement.envoyer(0, sac)
	_attendre_lignes(["objet : Épée (rare), 1, repris au coffre personnel"], "reprise du coffre")
	coffre.fenetre.fermer()


# Sur Jeanzantest, l'écran de fin attend « Recommencer » (vagues_chateau.gd).
func _passer_l_ecran_de_fin() -> void:
	var vagues := current_scene.get_node_or_null("Vagues")
	if vagues != null and vagues.get("_ecran") != null and vagues._ecran.est_ouvert():
		vagues._ecran._fermer()
