extends SceneTree
## =============================================================================
## test_aube_sans_hasard.gd — Le coffre de l'aube du grand siège, sans hasard
## =============================================================================
##   godot --headless --path . -s res://scripts/test_aube_sans_hasard.gd
## Sans scène : les réglages du siège, l'autoload Joueur, gains_fixes.gd.
## - il propose la pièce fixe de « coffre:aube », au niveau du héros, en trois versions
##   (arme, arc, magie) ; jamais de légendaire ;
## - une fois prise, plus rien pour ce héros ; un nouveau héros la retrouve ;
## - deux héros pareils : exactement les mêmes choix, sans faire avancer le hasard ;
## - chaque fois, une ligne au journal.
## Code de sortie 1 si un test échoue.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Butin := preload("res://scripts/butin.gd")

var _echecs := 0
var _journal: PackedStringArray = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var joueur := root.get_node("Joueur")
	joueur.reinitialiser()
	_verifier(GainsFixes.actif(), "grand siège : sans hasard")
	_verifier(GainsFixes.versions() == ["force", "agilite", "intelligence"], "trois versions : %s" % [GainsFixes.versions()])
	seed(11)
	var temoin := randi()
	seed(11)
	_journal.clear()
	var choix := GainsFixes.choix_de_l_aube(joueur)
	_verifier(randi() == temoin, "le hasard de Godot n'a pas avancé")
	var ecrits: Array = GainsFixes.reglages()["sources"][GainsFixes.SOURCE_AUBE]["objets"]
	_verifier(choix.size() == 3 and choix.all(func(cle: String) -> bool:
		var piece := Butin.objet_possede(cle)
		return (piece["id"] == ecrits[0]["objet"] and piece["rarete"] == ecrits[0]["rarete"]
			and int(piece.get("niveau", 0)) == joueur.personnage.obtenir_niveau())),
		"la pièce écrite, au niveau du héros, trois fois : %s" % [choix])
	_verifier(choix.map(func(cle: String) -> String: return Butin.objet_possede(cle).get("tendance", "")) == GainsFixes.versions(),
		"une version par style d'arme")
	_verifier(choix.all(func(cle: String) -> bool: return Butin.objet_possede(cle)["rarete"] != Butin.LEGENDAIRE), "aucun légendaire")
	_verifier(_journal.size() == 1 and _journal[0].contains("coffre de l'aube : il propose"), "au journal : %s" % (_journal[0] if not _journal.is_empty() else "rien"))
	_verifier(GainsFixes.choix_de_l_aube(joueur) == choix, "fermé, il propose encore la même chose")
	_journal.clear()
	GainsFixes.noter(joueur, GainsFixes.SOURCE_AUBE)
	_verifier(GainsFixes.choix_de_l_aube(joueur).is_empty(), "prise une fois : plus rien pour ce héros")
	_verifier(Array(_journal).any(func(l: String) -> bool: return l.contains("gagné une fois par ce héros : coffre:aube"))
		and Array(_journal).any(func(l: String) -> bool: return l.contains("déjà gagné par ce héros, il ne propose rien")),
		"au journal : gagnée, puis plus rien %s" % [_journal])
	var donnees: Dictionary = joueur.vers_dictionnaire()
	joueur.reinitialiser()
	_verifier(GainsFixes.choix_de_l_aube(joueur) == choix, "un nouveau héros la retrouve, la même")
	joueur.charger_dictionnaire(donnees)
	_verifier(GainsFixes.choix_de_l_aube(joueur).is_empty(), "la partie relue : toujours rien pour ce héros")
	Catalogue.choisir_reglages("")
	_verifier(not GainsFixes.actif(), "carte de jeu : le coffre d'avant")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
