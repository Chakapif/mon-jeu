extends SceneTree
## =============================================================================
## test_couleur_des_armes.gd — Une arme d'une meilleure couleur gagne toujours
## =============================================================================
##   godot --headless --path . -s res://scripts/test_couleur_des_armes.gd
## Jeanzantest, par le calcul : ce que vaut par seconde le premier sort de chaque arme,
## tenu sur un seul ennemi, tirs automatiques de l'arc compris. Avec chaque tenue, chaque
## coiffe et l'anneau, contre chaque sorte d'ennemi, toute arme bat toutes celles de la
## couleur en dessous. Les cartes de niveau n'en font pas partie.

const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const COULEURS := ["commun", "peu_commun", "rare", "epique", "legendaire"]
const ARMES := ["epee", "dague", "hache", "arc", "arbalete", "baton"]
const TENUES := ["cuirasse", "cape_elfe", "robe_magicien"]
const COIFFES := ["", "chapeau_magicien", "chapeau_magicien:legendaire", "couronne_elfe", "couronne_elfe:legendaire"]
const FAMILLES := ["squelette", "dragon", "gardien"]
const EN_BLANC := [80.0, 95.0]

var _echecs := 0
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	Catalogue.choisir_reglages("essai+jeanzantest")
	_joueur.relire_donnees()
	_en_blanc()
	_chaque_equipement()
	_le_tir_dore()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _porter(emplacement: String, cle: String) -> void:
	if cle == "":
		_joueur.personnage.equipement.retirer_objet(emplacement)
	else:
		_joueur.personnage.equipement.equiper_objet(emplacement, cle)


# Dégâts par seconde de ce qu'il porte, sur un squelette. Un tir doré n'est jamais critique.
func _par_seconde() -> float:
	var arme: String = _joueur.personnage.equipement.obtenir("arme")
	var tenue: String = _joueur.personnage.equipement.obtenir("torse")
	var sort := Catalogue.obtenir_capacite(Styles.sorts_de(arme, "", 1)[0])
	var attente := Styles.recharge(_joueur, sort)
	var coup := Styles.degats(_joueur, int(sort["degats"]), sort)
	var total := coup / attente
	if Styles.frappe_seule(arme):
		total = (coup + _tirs_seuls(sort, attente) * _tir_seul()) / attente
	elif sort.has("incantation_s"):
		total = coup * _boules_par_seconde(Styles.valeur(_joueur, "incantation", sort["incantation_s"]), attente,
			Styles.boule_instantanee_s(tenue) if Styles.style_de_la_tenue(tenue) == "mage" else 0.0)
	var une_sur := Styles.un_tir_dore_sur(_joueur, sort)
	var dores := 1.0 / une_sur if une_sur > 0 else 0.0
	var critique := 1.0 + Styles.valeur(_joueur, "critique", 0.0) * (float(Caracteristiques.reglage("critique_multiplie")) - 1.0)
	return total * ((1.0 - dores) * critique + dores * float(Styles.reglages()["fleche_doree"]["facteur"]))


# Entre deux touches 1, dès que son geste est fini, l'arc tire seul.
func _tirs_seuls(sort: Dictionary, attente: float) -> int:
	return ceili((attente - float(sort["duree_action"])) / Styles.recharge(_joueur, _fiche_du_tir_seul()) - 0.001)


func _tir_seul() -> float:
	return Styles.degats(_joueur, int(Catalogue.reglage("auto_attaque_degats_distance")), _fiche_du_tir_seul())


func _fiche_du_tir_seul() -> Dictionary:
	return Catalogue.obtenir_capacite("tir_rapide").merged({"id": "auto_attaque",
		"delai_recharge": Catalogue.reglage("auto_attaque_intervalle_distance_s")}, true)


# La recharge ne part qu'après la préparation. Une boule instantanée, puis autant de
# préparées qu'il vaut mieux en lancer avant la suivante.
func _boules_par_seconde(preparation: float, attente: float, instantanee_s: float) -> float:
	if instantanee_s <= 0.0:
		return 1.0 / (preparation + attente)
	return range(20).map(func(preparees: int) -> float:
		return (preparees + 1) / maxf(attente + preparees * (preparation + attente), instantanee_s)).max()


func _en_blanc() -> void:
	print("\n-- En blanc, sans tenue --")
	_porter("torse", "")
	var valeurs := {}
	for arme: String in ARMES:
		_porter("arme", arme)
		valeurs[arme] = snappedf(_par_seconde(), 0.1)
	_verifier(valeurs.values().min() >= EN_BLANC[0] and valeurs.values().max() <= EN_BLANC[1],
		"chaque arme fait de %d à %d par seconde %s" % [EN_BLANC[0], EN_BLANC[1], valeurs])
	_porter("arme", "dague_rouillee")
	var rouillee := _par_seconde()
	_verifier(rouillee < 0.6 * valeurs.values().min(), "la dague rouillée reste loin derrière : %.1f" % rouillee)


func _chaque_equipement() -> void:
	print("\n-- Avec chaque équipement --")
	var tenues := [""]
	for tenue: String in TENUES:
		tenues.append_array(COULEURS.map(func(couleur: String) -> String: return Butin.cle(tenue, couleur)))
	var anneaux := [""] + COULEURS.map(func(couleur: String) -> String: return Butin.cle("anneau_elfique", couleur))
	var vus := 0
	var fautes := {}
	var pires := {}
	for tenue: String in tenues:
		for coiffe: String in COIFFES:
			for anneau: String in anneaux:
				_porter("torse", tenue)
				_porter("casque", coiffe)
				_porter("bouclier", anneau)
				vus += 1
				var porte := " + ".join([tenue, coiffe, anneau].filter(func(cle: String) -> bool: return cle != ""))
				for famille: String in FAMILLES:
					var serre := _le_plus_serre(famille)
					if serre[0] <= 1.0:
						fautes[famille] = fautes.get(famille, 0) + 1
					if not pires.has(famille) or serre[0] < pires[famille][0]:
						pires[famille] = [serre[0], "%s : %s" % [porte if porte != "" else "rien", serre[1]]]
	_verifier(vus == 480 and fautes.is_empty(), "%d équipements, la couleur au-dessus gagne toujours ; fautes : %s" % [vus, fautes])
	for famille: String in pires:
		print("  le plus serré, %s, %+.1f %% : %s" % [famille, 100.0 * pires[famille][0] - 100.0, pires[famille][1]])


# La moins bonne arme de chaque couleur contre la meilleure de celle d'en dessous.
func _le_plus_serre(famille: String) -> Array:
	var serre := [INF, ""]
	var dessous := [INF, ""]
	for couleur: String in COULEURS:
		var valeurs := {}
		for arme: String in ARMES:
			_porter("arme", Butin.cle(arme, couleur))
			valeurs[_par_seconde() * float(Styles.contre(_joueur).get(famille, 1.0))] = arme
		var moindre: float = valeurs.keys().min()
		if dessous[1] != "" and moindre / dessous[0] < serre[0]:
			serre = [moindre / dessous[0], "%s %s %.0f, %s %.0f" % [valeurs[moindre], couleur, moindre, dessous[1], dessous[0]]]
		var meilleure: float = valeurs.keys().max()
		dessous = [meilleure, "%s %s" % [valeurs[meilleure], couleur]]
	return serre


func _le_tir_dore() -> void:
	print("\n-- Un tir doré sur combien --")
	_porter("casque", "")
	_porter("bouclier", "")
	var lus := {}
	for couleur: String in COULEURS:
		_porter("torse", Butin.cle("cape_elfe", couleur))
		lus[couleur] = ["arc", "arbalete", "baton"].map(func(arme: String) -> int:
			_porter("arme", arme)
			return Styles.un_tir_dore_sur(_joueur, Catalogue.obtenir_capacite(Styles.sorts_de(arme, "", 1)[0])))
	_verifier(lus == {"commun": [5, 5, 5], "peu_commun": [5, 5, 5], "rare": [4, 4, 4], "epique": [4, 4, 4], "legendaire": [3, 3, 3]},
		"la boule de feu comme la flèche, selon la cape %s" % [lus])
	var texte := Styles.description(Catalogue.obtenir_objet("cape_elfe:legendaire"))
	_verifier("boule de feu" in texte and "sur 3" in texte and not "{" in texte, "la cape le dit : %s" % texte)
	var autres := {}
	for cas in [["cuirasse", "arc"], ["cuirasse", "baton"], ["robe_magicien", "baton"], ["cape_elfe", "epee"]]:
		_porter("torse", cas[0])
		_porter("arme", cas[1])
		autres[" ".join(cas)] = Styles.un_tir_dore_sur(_joueur, Catalogue.obtenir_capacite(Styles.sorts_de(cas[1], "", 1)[0]))
	_verifier(autres.values().max() == 0, "jamais sans la cape, ni avec une épée %s" % [autres])
