extends SceneTree
## =============================================================================
## test_mana.gd — Remontée de la mana, maximum et potion, sur les deux cartes
## =============================================================================
##   godot --headless --path . -s res://scripts/test_mana.gd --fixed-fps 60

const Cartes := preload("res://scripts/cartes.gd")
const ManaDesSorts := preload("res://scripts/mana_des_sorts.gd")
const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	for i in 10:
		await physics_frame


func _regen() -> Regeneration:
	return current_scene.get_node("Player/Regeneration")


func _perso() -> Personnage:
	return root.get_node("Joueur").personnage


# Secondes, image par image, pour remplir une barre vide. En combat, on relance
# l'attente à chaque image.
func _duree_remplissage(en_combat: bool) -> float:
	var regen := _regen()
	_perso().definir_mana(0)
	regen.signaler_combat()
	if not en_combat:
		regen.avancer_temps(Regeneration.DELAI_SANS_COMBAT)
	# L'attente en a déjà rendu : la durée est ramenée à la barre entière.
	var depart := _perso().obtenir_mana()
	var images := 0
	while _perso().obtenir_mana() < _perso().obtenir_mana_max() and images < 60 * 1000:
		if en_combat:
			regen.signaler_combat()
		regen.avancer_temps(1.0 / 60.0)
		images += 1
	return images / 60.0 * _perso().obtenir_mana_max() / (_perso().obtenir_mana_max() - depart)


# Plus grand saut de la mana affichée d'une image à l'autre, pendant 2 s de jeu.
func _plus_grand_saut() -> int:
	_perso().definir_mana(0)
	_regen().signaler_combat()
	_regen().avancer_temps(Regeneration.DELAI_SANS_COMBAT)
	var barre: ProgressBar = current_scene.get_node("Hud/Racine/ZoneVitales/BarreMana")
	var avant := barre.value
	var saut := 0.0
	for i in 120:
		await physics_frame
		saut = maxf(saut, barre.value - avant)
		avant = barre.value
	return int(saut)


func _lancer() -> void:
	print("\n-- Carte de jeu --")
	await _ouvrir("jeu")
	_verifier(_perso().obtenir_mana_max() == 1000, "maximum 1000 (%d)" % _perso().obtenir_mana_max())
	var duree := _duree_remplissage(false)
	_verifier(absf(duree - 200.0) < 0.1, "barre pleine hors combat en 200 s, comme avant (%.2f)" % duree)
	_perso().definir_mana(100)
	for i in 600:
		_regen().signaler_combat()
		_regen().avancer_temps(1.0 / 60.0)
	_verifier(_perso().obtenir_mana() == 100, "rien en combat")
	_verifier(Catalogue.obtenir_objet("potion_mana")["rend_mana"] == 200, "potion : 200")
	# Une partie d'essai enregistrée avec 3000 de mana, barre presque vide.
	var ancienne: Dictionary = root.get_node("Joueur").vers_dictionnaire()
	ancienne["personnage"]["mana_max"] = 3000
	ancienne["personnage"]["mana"] = 15

	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	_verifier(_perso().obtenir_mana_max() == 1000, "1000 au maximum (%d)" % _perso().obtenir_mana_max())
	duree = _duree_remplissage(false)
	_verifier(absf(duree - 20.0) < 0.1, "barre pleine hors combat en 20 s (%.2f)" % duree)
	# En combat, 100 s sans arme ; chaque arme a son retour de mana (mana_des_sorts.json,
	# « par_arme ») : l'épée et l'arc en rendent moins, le bâton plus, pour que la barre se
	# vide en 30 à 40 s quand on enchaîne tout, quelle que soit l'arme.
	var colonne := ForceDesSorts.colonne_de(_perso().arme_de_combat())
	var retour := ManaDesSorts.retour(colonne) * (1.0 + _perso().hate())
	duree = _duree_remplissage(true)
	_verifier(absf(duree - 100.0 / retour) < 0.1, "barre pleine en combat en 100 s divisées par le retour de l'arme en main (%s, × %.2f) : %.2f s attendues (%.2f)" % [
		colonne, retour, 100.0 / retour, duree])
	var saut := await _plus_grand_saut()
	_verifier(saut > 0 and saut <= 3, "à l'écran, 3 points au plus par image (%d)" % saut)
	var potion := Catalogue.obtenir_objet("potion_mana")
	_verifier(_perso().effet_de_potion(potion) == Vector2i(0, 300) and "30 %" in potion["description"],
		"potion : 30 % du maximum (300), texte compris")

	print("\n-- Partie existante --")
	_perso().charger_dictionnaire(ancienne["personnage"])
	_verifier(_perso().obtenir_mana_max() == 1000 and _perso().obtenir_mana() == 15,
		"maximum recalculé à 1000, 15 gardés (%d / %d)" % [_perso().obtenir_mana(), _perso().obtenir_mana_max()])
	var reste: Dictionary = _perso().vers_dictionnaire()
	# La classe de la carte peut remplacer un sort (« remplacements ») ; rien d'autre ne se perd.
	var remplaces: Dictionary = Catalogue.obtenir_classe(Personnage.CLASSE_PAR_DEFAUT).get("remplacements", {})
	var perdus: Array = ancienne["personnage"]["sorts"]["connus"].filter(
		func(id): return not remplaces.get(id, id) in reste["sorts"]["connus"])
	_verifier(reste["niveau"] == ancienne["personnage"]["niveau"] and perdus.is_empty(),
		"niveau gardé, aucun sort perdu %s" % [perdus])
	_perso().definir_mana(42)
	_perso().charger_dictionnaire(_perso().vers_dictionnaire())
	_verifier(_perso().obtenir_mana() == 42 and _perso().obtenir_mana_max() == 1000,
		"rechargée ensuite : la mana reste ce qu'elle était")

	await _ouvrir("jeu")
	_verifier(_perso().obtenir_mana_max() == 1000, "retour sur la carte de jeu : 1000 (%d)" % _perso().obtenir_mana_max())

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
