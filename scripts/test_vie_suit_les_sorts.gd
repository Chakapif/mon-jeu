extends SceneTree
## =============================================================================
## test_vie_suit_les_sorts.gd — La vie des boss suit la force des sorts (règle éteinte par défaut)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vie_suit_les_sorts.gd
## Éteinte (data/vie_suit_les_sorts.json) : rien ne change, au coup près. Allumée pour le test :
## le facteur suit ce que la sonde a mesuré au niveau 10 à l'épée (38509 contre 38516), les
## boss déjà repris à la main repartent de leur valeur d'avant, et un tableau donne, boss par
## boss, la vie avant et après au niveau et avec l'arme de son test. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")

## Boss, niveau et colonne de l'arme de son test (test_boss_*, test_lieu_*, test_gardiens…).
const LIGNES := [
	["Griffon", 60, "distance"], ["Kraken", 60, "distance"], ["Phénix", 60, "distance"],
	["Sorcier", 60, "distance"], ["Ver de terre", 1, "contact"], ["Ver de terre", 60, "distance"],
	["Élémentaire de foudre", 1, "contact"], ["Gardien ogre", 10, "contact"], ["Gardien ogre", 60, "baton"],
	["Cethiel", 20, "contact"], ["Roi du tumulus", 10, "contact"], ["Gardien des orages", 5, "contact"],
	["Veillé", 10, "contact"], ["Feux, fonceur", 10, "contact"], ["Seigneur draugr", 10, "contact"],
	["Garm", 5, "contact"]]
const TIENT := {"Roi du tumulus": "roi_du_tumulus", "Gardien des orages": "gardien_orages",
	"Veillé": "veille_de_l_eglise", "Feux, fonceur": "feux_fonceur", "Seigneur draugr": "seigneur_draugr",
	"Garm": "garm"}

var _echecs := 0
var _perso: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_perso = root.get_node("Joueur").personnage
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 60:
		await physics_frame
	_eteinte()
	_allumee()
	_tableau()
	VieSuitLesSorts.force = null
	VieSuitLesSorts.colonne_forcee = ""
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _eteinte() -> void:
	print("\n-- Éteinte --")
	_verifier(VieSuitLesSorts.donnees()["actif"] == false, "éteinte dans les données")
	_verifier(not VieSuitLesSorts.actif(), "elle ne s'allume pas d'elle-même")
	var uns := true
	for niveau: int in [1, 10, 30, 60]:
		for colonne: String in ["contact", "distance", "baton"]:
			uns = uns and VieSuitLesSorts.facteur(niveau, colonne) == 1.0
	_verifier(uns, "facteur 1.0 partout, aux niveaux 1, 10, 30, 60 et dans les trois colonnes")
	_verifier(VieSuitLesSorts.avant("roi_du_tumulus.tient_s", 60.0) == 60.0 \
		and VieSuitLesSorts.avant("griffon.vie_s", 180.0) == 180.0 \
		and VieSuitLesSorts.avant("gardiens.vie_part", 2.14, "gardien_ogre") == 2.14,
		"les boss repris à la main gardent leur valeur d'aujourd'hui")
	_verifier(not VieSuitLesSorts.est_un_boss("roi_du_tumulus"), "aucun ennemi n'est suivi")
	var noeud := current_scene
	var a := ExamenDegats.seuil_pour(noeud, 8.0)
	var b := ExamenDegats.vie_pour(noeud, 8.0)
	VieSuitLesSorts.force = false
	_verifier(ExamenDegats.seuil_pour(noeud, 8.0) == a and ExamenDegats.vie_pour(noeud, 8.0) == b,
		"ExamenDegats rend le même nombre, au point près (%.3f, %d)" % [a, b])
	VieSuitLesSorts.force = null


func _allumee() -> void:
	print("\n-- Allumée pour le test --")
	VieSuitLesSorts.force = true
	# La sonde, épée au niveau 10 : coup puissant 215 → 205, foudre 606 → 1090, coup rapide
	# 86 → 78 ; la boule de feu suit la foudre (1049 / 409 contre 1748 / 682). Les quatre
	# sorts d'une ouverture à l'épée, comptés ainsi : 1,59 (le pilote du tumulus, qui lance
	# aussi les poignards, trois lames au lieu d'une : 1,9).
	var dix := VieSuitLesSorts.facteur(10, "contact")
	_verifier(dix > 1.55 and dix < 1.65, "épée, niveau 10 : une ouverture coûte %.2f fois plus qu'avant (le calcul de la sonde : 1,59)" % dix)
	_verifier(VieSuitLesSorts.facteur(60, "contact") > dix, "plus haut, les talents acquis la font monter (%.2f au niveau 60)" % VieSuitLesSorts.facteur(60, "contact"))
	_verifier(VieSuitLesSorts.facteur(60, "baton") > VieSuitLesSorts.facteur(60, "contact"), "le bâton, avec Orage et Feu ardent, plus encore (%.2f)" % VieSuitLesSorts.facteur(60, "baton"))
	_verifier(VieSuitLesSorts.avant("roi_du_tumulus.tient_s", 60.0) == 40.0, "le roi du tumulus repart de 40 s, pas de 60")
	_verifier(VieSuitLesSorts.avant("griffon.vie_s", 180.0) == 140.0, "le Griffon repart de 140 s")
	_verifier(VieSuitLesSorts.avant("gardiens.vie_part", 2.14, "gardien_ogre") == 1.78, "l'ogre des îles repart de 1,78")
	# Le système des créatures réalistes ne vit que sur la carte d'essai : lues dans son fichier.
	var iles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Realistes.CHEMIN))
	var suivis := 0
	for creature: String in iles["gardiens"]:
		var combat: String = iles["gardiens"][creature]["comme"]
		var part := Realistes.part_au_niveau(iles["vie_part"][combat], 60)
		if VieSuitLesSorts.avant("gardiens.vie_part", part, combat) < part:
			suivis += 1
	_verifier(suivis == iles["gardiens"].size() and suivis > 0,
		"les %d créatures des îles repartent de la part d'avant, au nom du combat qu'elles reprennent : jamais durcies deux fois" % suivis)
	_verifier(VieSuitLesSorts.est_un_boss("roi_du_tumulus") and not VieSuitLesSorts.est_un_boss("squelette_guerrier"),
		"le roi est suivi, un squelette non")
	var noeud := current_scene
	VieSuitLesSorts.force = false
	var avant := ExamenDegats.vie_pour(noeud, 8.0)
	VieSuitLesSorts.force = true
	VieSuitLesSorts.colonne_forcee = "contact"
	var apres := ExamenDegats.vie_pour(noeud, 8.0)
	var voulu := VieSuitLesSorts.facteur(ExamenDegats.niveau_du_combat(noeud), "contact")
	_verifier(absf(float(apres) / avant - voulu) < 0.01, "ExamenDegats : %d → %d, ×%.2f" % [avant, apres, voulu])
	VieSuitLesSorts.force = false
	var seuil := ExamenDegats.seuil_pour(noeud, 8.0)
	VieSuitLesSorts.force = true
	_verifier(ExamenDegats.seuil_pour(noeud, 8.0) == seuil, "un seuil d'examen ne bouge pas (%.0f) : une ouverture ne tient plus dans sa fenêtre" % seuil)
	VieSuitLesSorts.colonne_forcee = ""
	VieSuitLesSorts.force = null


func _tableau() -> void:
	print("\n-- Vie des boss, règle éteinte puis allumée (niveau et arme de leur test) --")
	print("| Boss | Niveau | Arme | Avant | Après | × |")
	print("|---|---|---|---|---|---|")
	for ligne: Array in LIGNES:
		_au_niveau(ligne[1])
		VieSuitLesSorts.colonne_forcee = ligne[2]
		VieSuitLesSorts.force = false
		var avant := _vie(ligne[0])
		VieSuitLesSorts.force = true
		var apres := _vie(ligne[0])
		print("| %s | %d | %s | %d | %d | %.2f |" % [ligne[0], ligne[1], ligne[2], avant, apres, float(apres) / maxf(avant, 1.0)])
	VieSuitLesSorts.force = null
	VieSuitLesSorts.colonne_forcee = ""
	_verifier(true, "tableau écrit")


func _au_niveau(niveau: int) -> void:
	if _perso.obtenir_niveau() != niveau:
		_perso.perdre_les_niveaux()
		_perso.gagner_niveaux(niveau - 1)


# Comme le jeu la calcule pour ce boss (voir la liste de vie_suit_les_sorts.json).
func _vie(nom: String) -> float:
	var noeud := current_scene
	var corps: Node = noeud.get_node_or_null("Player")
	match nom:
		"Griffon":
			return ExamenDegats.vie_pour(noeud, VieSuitLesSorts.avant("griffon.vie_s", float(ReglagesBossFinal.lire("air")["griffon"]["vie_s"])))
		"Kraken":
			return ExamenDegats.seuil_pour(noeud, float(_cle(ReglagesBossFinal.lire("eau"), "a_frapper_s")))
		"Phénix":
			return ExamenDegats.seuil_pour(noeud, float(ReglagesBossFinal.lire("feu")["piege"]["duree_s"]))
		"Sorcier":
			return ExamenDegats.vie_pour(noeud, float(ReglagesBossFinal.lire("ossature")["sorcier"]["morceau_s"]), ReglagesBossFinal.SORCIER)
		"Ver de terre":
			var ver: Dictionary = ReglagesBossFinal.lire("terre")["ver"]
			return ceili(ExamenDegats.seuil_pour(noeud, float(ver["examen_s"])) * float(ver["vie_en_examens"]))
		"Élémentaire de foudre":
			return 2.0 * ExamenDegats.seuil_pour(noeud, float(_cle(ReglagesBossFinal.lire("foudre"), "examen_s")))
		"Gardien ogre":
			var part := Realistes.part_au_niveau(JSON.parse_string(FileAccess.get_file_as_string(Realistes.CHEMIN))["vie_part"]["gardien_ogre"],
				_perso.obtenir_niveau())
			var combat := float(_cle(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json")), "combat_s"))
			return VieSelonNiveau.vie_pour(corps, combat, "rare") * VieSuitLesSorts.avant("gardiens.vie_part", part, "gardien_ogre") \
				* VieSuitLesSorts.facteur_du_heros(root.get_node("Joueur"))
		"Cethiel":
			return VieSelonNiveau.vie_pour(corps, VieSelonNiveau.reglage("cethiel_duree_s"), "rare") \
				* VieSuitLesSorts.facteur_du_heros(root.get_node("Joueur"))
	var id: String = TIENT[nom]
	var pnj := Catalogue.obtenir_pnj(id)
	var tient := float(pnj["tient_s"])
	if VieSuitLesSorts.est_un_boss(id):
		tient = VieSuitLesSorts.avant(id + ".tient_s", tient) * VieSuitLesSorts.facteur_du_heros(root.get_node("Joueur"))
	var rarete := RegleDegats.rarete_de_reference(id, pnj["famille"])
	return RegleDegats.vie(tient, _perso.obtenir_niveau(), rarete) if rarete != "" \
		else RegleDegats.vie_sans_reference(tient, _perso.facteur_de_degats())


# La première valeur de [param nom], où qu'elle soit dans [param d].
func _cle(d: Variant, nom: String) -> Variant:
	if d is Dictionary:
		if d.has(nom):
			return d[nom]
		for v: Variant in d.values():
			var r: Variant = _cle(v, nom)
			if r != null:
				return r
	return null
