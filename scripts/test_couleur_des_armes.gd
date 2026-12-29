extends SceneTree
## =============================================================================
## test_couleur_des_armes.gd — Une arme d'une meilleure couleur gagne toujours
## =============================================================================
##   godot --headless --path . -s res://scripts/test_couleur_des_armes.gd
## Jeanzantest, par le calcul : ce que vaut par seconde le premier sort de chaque arme,
## tenu sur un seul ennemi, tirs automatiques de l'arc compris. Pour chaque tenue dans
## chaque couleur, toute arme bat toutes celles de la couleur en dessous.

const Butin := preload("res://scripts/butin.gd")
const COULEURS := ["commun", "peu_commun", "rare", "epique", "legendaire"]
const ARMES := ["epee", "dague", "hache", "arc", "arbalete", "baton"]
const TENUES := ["cuirasse", "cape_elfe", "robe_magicien"]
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
	_chaque_tenue()
	_le_tir_dore()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _porter(emplacement: String, cle: String) -> void:
	_joueur.inventaire.vider()
	_joueur.desequiper(emplacement)
	if cle != "":
		_joueur.inventaire.ajouter(cle)
		_joueur.equiper(emplacement, cle)


# Dégâts par seconde de ce qu'il porte.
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
	return total * (1.0 + (float(Styles.reglages()["fleche_doree"]["facteur"]) - 1.0) / une_sur if une_sur > 0 else 1.0)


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


func _chaque_tenue() -> void:
	print("\n-- Avec chaque tenue --")
	var tenues := [""]
	for tenue: String in TENUES:
		tenues.append_array(COULEURS.map(func(couleur: String) -> String: return Butin.cle(tenue, couleur)))
	var fautes := []
	var serre := [INF, ""]
	for tenue: String in tenues:
		_porter("torse", tenue)
		var valeurs := {}
		for arme: String in ARMES:
			for couleur: String in COULEURS:
				_porter("arme", Butin.cle(arme, couleur))
				valeurs[[arme, couleur]] = _par_seconde()
		for mieux: Array in valeurs:
			for moins: Array in valeurs:
				if COULEURS.find(mieux[1]) <= COULEURS.find(moins[1]):
					continue
				var rapport: float = valeurs[mieux] / valeurs[moins]
				var texte := "%s : %s %.0f, %s %.0f" % [tenue if tenue != "" else "sans tenue",
					" ".join(mieux), valeurs[mieux], " ".join(moins), valeurs[moins]]
				if rapport <= 1.0:
					fautes.append(texte)
				if rapport < serre[0]:
					serre = [rapport, texte]
	_verifier(fautes.is_empty(), "%d tenues, la couleur au-dessus gagne toujours ; %d faute(s) %s" % [tenues.size(), fautes.size(), fautes.slice(0, 6)])
	print("  le plus serré, %.1f %% : %s" % [100.0 * serre[0] - 100.0, serre[1]])


func _le_tir_dore() -> void:
	print("\n-- Un tir doré sur combien --")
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
