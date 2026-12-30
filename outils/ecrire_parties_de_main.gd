extends SceneTree
## =============================================================================
## ecrire_parties_de_main.gd — Quatre parties enregistrées par le jeu d'avant #703
## =============================================================================
## Déjà fait, à ne pas rejouer sur le jeu d'aujourd'hui : joué sur main 779f12996, avec ce
## fichier et scripts/partie_de_main.gd ajoutés :
##   godot --headless --path . -s res://outils/ecrire_parties_de_main.gd
## Des héros inventés, faits, enregistrés puis relus par les fonctions du jeu. À côté de
## chaque partie, « .etat.json » dit ce que ce jeu-là en a relu. Voir test_partie_de_main.gd.

const Butin := preload("res://scripts/butin.gd")
const PartieDeMain := preload("res://scripts/partie_de_main.gd")
const ICI := Vector3(12.0, 1.0, -34.0)

var _joueur: Node
var _auto: Node
var _echecs := 0


func _initialize() -> void:
	_ecrire.call_deferred()


func _exiger(ok: bool, quoi: String) -> void:
	if not ok:
		_echecs += 1
		print("[ECHEC] ", quoi)


func _ecrire() -> void:
	_joueur = root.get_node("Joueur")
	_auto = root.get_node("Sauvegarde")
	Catalogue.choisir_reglages("essai")
	_exiger(not Catalogue.systeme_actif("caracteristiques"), "ce jeu a déjà les caractéristiques")
	DirAccess.make_dir_recursive_absolute(PartieDeMain.DOSSIER)
	for nom: String in PartieDeMain.HEROS if _echecs == 0 else []:
		seed(5)
		_auto.chemin = PartieDeMain.fichier(nom)
		_auto.coffre.vider()
		_auto.compte = {}
		_auto._vider_la_carte()
		_joueur.talents.relire_les_arbres({})
		_joueur.reinitialiser()
		call("_" + nom)
		_exiger(_auto.sauvegarder(ICI, _joueur), "%s : pas écrite" % nom)
		var fait := PartieDeMain.etat(_joueur, _auto)
		_joueur.reinitialiser()
		_exiger(_auto.charger(_joueur)["reussite"], "%s : pas relue" % nom)
		_joueur.talents.remettre_l_arbre()
		var relu := PartieDeMain.etat(_joueur, _auto)
		for ecart: String in PartieDeMain.ecarts(fait, relu):
			print("  %s, relu par le même jeu : %s" % [nom, ecart])
		var a_cote := FileAccess.open(_auto.chemin.replace(".json", ".etat.json"), FileAccess.WRITE)
		a_cote.store_string(JSON.stringify({"etat": relu, "barres": PartieDeMain.barres(_joueur)}, "\t"))
		a_cote.close()
		print("%s : niveau %d, %d portés, %d cases au sac, %d au coffre, %d points mis, %d restants, %s" % [nom, relu["niveau"],
			relu["equipement"].size(), relu["sac"].size(), relu["coffre"].size(), relu["points_mis"], relu["points_restants"],
			PartieDeMain.barres(_joueur)])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _porter(cles: Array) -> void:
	for cle: String in cles:
		_joueur.inventaire.ajouter(cle)
		_exiger(_joueur.equiper(Catalogue.obtenir_objet(cle).get("emplacement", ""), cle), "%s : pas équipé" % cle)


func _ranger(cles: Array) -> void:
	for cle: String in cles:
		_exiger(not Catalogue.obtenir_objet(cle).is_empty() and _joueur.inventaire.ramasser(cle), "%s : pas au sac" % cle)


# Des points là où ils tiennent, dans l'ordre de l'arbre, en en gardant [param reste].
func _apprendre(reste: int) -> void:
	for talent: Dictionary in _joueur.talents.talents():
		while _joueur.talents.points_restants() > reste and _joueur.talents.mettre(talent["id"]):
			pass


# --- Les héros ------------------------------------------------------------------------

## Niveau 1, sans rien.
func _debutant() -> void:
	pass


## Niveau 25, à l'épée : qualités mêlées, un sac à trous, une quête en cours, un coffre.
func _bretteur() -> void:
	var perso: Personnage = _joueur.personnage
	perso.gagner_niveaux(24)
	perso.ajouter_experience(37)
	_porter(["epee:rare:25", "ecu:peu_commun:22", "casque:epique:25", "cuirasse:rare:24", "cape", "bottes:peu_commun:19",
		"collier:rare:25", "anneau_vie:rare:20", "anneau_vie:rare:21", "gemme:epique:23", "gantelets:rare:25::endurance"])
	_ranger(["epee:rare:25", "epee:rare:25", "arc:rare:23", "casque:peu_commun:12", "epee", "dague:rare", "hache:epique:25::brulure"])
	_joueur.inventaire.ajouter("potion_vie", 27)
	_joueur.inventaire.ajouter("buche", 14)
	_joueur.inventaire.deplacer(0, _joueur.inventaire, 20)
	_joueur.inventaire.deplacer(2, _joueur.inventaire, 15)
	_joueur.inventaire.gagner_pieces(12345)
	_joueur.inventaire.proteger("epee:rare:25")
	_joueur.inventaire.proteger("arc:rare:23")
	_joueur.poser_dans_barre(0, "arc:rare:23")
	_joueur.poser_dans_barre(3, "potion_vie")
	_joueur.vague = 4
	_auto.coffre.ajouter("epee:rare:25", 2)
	_auto.coffre.ajouter("robe_magicien:epique:18")
	_auto.coffre.ajouter("potion_mana", 45)
	_auto.coffre.deplacer(0, _auto.coffre, 99)
	_auto.au_sol = [{"cle": "arbalete:rare:25", "quantite": 1, "position": [4.0, 1.0, -7.0]}]
	_auto.compte["essai"] = {"garde": true}
	_exiger(_joueur.quetes.accepter("quete_squelettes"), "quête acceptée")
	_joueur.quetes.noter_mort("squelette")
	_apprendre(5)


## Niveau 40, une longue-vue à la main : son arc attend, rangé.
func _guetteur() -> void:
	_joueur.personnage.gagner_niveaux(39)
	_porter(["arc:epique:40", "cape_elfe:rare:38", "bottes:epique:40", "longue_vue"])
	_ranger(["dague:epique:39", "potion_mana"])
	_apprendre(0)


## Niveau 60, à l'arc, tout en légendaire, le sac plein, un coffre garni, deux arbres de
## talents, une quête rendue : Maëlle l'accompagne et attend sa réponse.
func _archer() -> void:
	var perso: Personnage = _joueur.personnage
	perso.gagner_niveaux(58)
	_porter(["arc:legendaire:60", "ecu:legendaire:60", "casque:legendaire:60::critique", "cape_elfe:legendaire:60",
		"collier:legendaire:60", "epaulieres:legendaire:60", "cape:legendaire:60", "brassards:legendaire:60",
		"gantelets:legendaire:60", "ceinturon:legendaire:60", "jambieres:legendaire:60", "bottes:legendaire:60",
		"anneau_vie:legendaire:60", "anneau_esprit:legendaire:60", "gemme:legendaire:60", "grimoire:legendaire:60"])
	var quetes: Object = _joueur.quetes
	_exiger(quetes.accepter("quete_squelettes"), "quête acceptée")
	while quetes.situation("quete_squelettes") == "en_cours":
		quetes.noter_mort("squelette")
	var choisi := Butin.objet_possede(quetes.objets_au_choix("quete_squelettes")[0])
	_exiger(quetes.rendre("quete_squelettes", perso, _joueur.inventaire, Butin.cle(choisi["id"], choisi["rarete"], 60)), "quête rendue")
	_exiger(quetes.donneur_attend("pnj_villageoise") and perso.obtenir_niveau() == 60, "Maëlle attend, niveau 60")
	_apprendre(0)
	_joueur.talents.chez_le_maitre = true
	_exiger(_joueur.talents.utiliser(1), "second arbre")
	_apprendre(7)
	_joueur.talents.chez_le_maitre = false
	_joueur.marchand.renouveler_si_besoin(quetes, RandomNumberGenerator.new(), 60, "arc:legendaire:60")
	_ranger(["hache:rare:58", "epaulieres:epique:60"])
	for cle: String in ["hache:rare:58", "epaulieres:epique:60"]:
		_exiger(_joueur.marchand.vendre(cle, _joueur.inventaire) == "", "%s : pas vendu" % cle)
	_joueur.inventaire.gagner_pieces(987654)
	_joueur.inventaire.ajouter("potion_vie", 20)
	_ranger(["epee:legendaire:60::givre", "arc:legendaire:60", "casque:legendaire:60"])
	var niveau := 60
	while _joueur.inventaire.peut_recevoir("epee:epique:%d" % niveau):
		for id: String in ["epee", "robe_magicien", "anneau_vie"]:
			_joueur.inventaire.ramasser("%s:epique:%d" % [id, niveau])
		niveau -= 1
	_joueur.poser_dans_barre(1, "epee:legendaire:60::givre")
	for id: String in ["epee", "arc", "baton", "cuirasse", "gemme"]:
		for rarete: String in ["peu_commun", "rare", "epique", "legendaire"]:
			_auto.coffre.ajouter("%s:%s:60" % [id, rarete])
	perso.restaurer_tout()  # pleine : ses maximums peuvent changer
