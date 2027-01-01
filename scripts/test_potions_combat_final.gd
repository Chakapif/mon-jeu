extends SceneTree
## =============================================================================
## test_potions_combat_final.gd — Boire pendant tout le combat final
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_potions_combat_final.gd
## Carte d'essai, vraies plateformes des cinq esprits. À chaque étape, une vraie touche
## de la barre d'objets : l'effet commence, se voit, survit au changement de lieu, et
## finit à l'heure. Sans limite de nombre.

const Cartes := preload("res://scripts/cartes.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Etape := CombatFinal.Etape
const ELEMENTS := ["air", "eau", "feu", "terre", "foudre"]
const POTIONS := ["potion_vitesse", "potion_resistance", "potion_force", "potion_regeneration"]
const CHAMPS := {"potion_vitesse": "vitesse", "potion_resistance": "degats_recus", "potion_force": "degats"}
const DUREE := 20.0

var _nb := 0
var _echecs := 0
var _donnees: Node
var _heros: Personnage
var _joueur: CharacterBody3D
var _boss: CombatFinal
var _barre: CanvasLayer
var _bues := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		await physics_frame
	await process_frame


func _lancer() -> void:
	print("=== Potions pendant le combat final ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_donnees = root.get_node("Joueur")
	_donnees.reinitialiser()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	root.get_node("Sauvegarde").actif = false
	_heros = _donnees.personnage
	_joueur = current_scene.get_node("Player")
	_boss = get_first_node_in_group("boss_final")
	_barre = current_scene.get_node("BarreEffets")
	_heros.gagner_niveaux(59)
	_heros.invulnerable = true
	for i in POTIONS.size():
		_donnees.inventaire.ajouter(POTIONS[i], 30)
		current_scene.get_node("Hud")._barre_objets._poser(POTIONS[i], i)
	_boss.entrer()
	await _secondes(1.0)
	_verifier(_boss.en_cours(), "le combat a commencé")
	await _boire_et_voir("dans le duel")
	# L'effet passe d'un lieu à l'autre : du Néant à une plateforme, puis retour.
	for element: String in ELEMENTS:
		_boss.aller_a_la_phase(ELEMENTS.find(element) + 1)
		await _secondes(1.0)
		var id := await _boire()
		await _secondes(2.0)
		var avant: float = _heros.effets.restant(id)
		_boss.aller_a_la_plateforme(element)
		await _secondes(2.0)
		var reste: float = _heros.effets.restant(id)
		_verifier(_boss.etape == Etape.PLATEFORME and _heros.effets.en_cours() == [id] and reste < avant and avant - reste < 6.0,
			"%s : l'effet passe avec le héros, le temps continue (%.1f puis %.1f s)" % [element, avant, reste])
		_verifier(_a_l_ecran(id), "  son icône est toujours là")
		await _boire_et_voir("  sur la plateforme %s" % element)
	_boss.aller_a_la_phase(6)
	await _secondes(1.0)
	_verifier(_boss.etape == Etape.DERNIER_DUEL, "dernier duel")
	await _boire_et_voir("dans le dernier duel")
	await _la_mort()
	print("\nBilan : %d / %d tests réussis, %d potions bues" % [_nb - _echecs, _nb, _bues])
	quit(1 if _echecs > 0 else 0)


# La touche Alt + 1 à 4, comme le joueur. Une autre potion à chaque fois.
func _boire() -> String:
	var rang := _bues % POTIONS.size()
	var id: String = POTIONS[rang]
	var avant: int = _donnees.inventaire.compter(id)
	for appui in [true, false]:
		var touche := InputEventKey.new()
		touche.keycode = KEY_1 + rang as Key
		touche.physical_keycode = touche.keycode
		touche.alt_pressed = true
		touche.pressed = appui
		Input.parse_input_event(touche)
	await _secondes(0.1)
	_bues += 1
	_verifier(_donnees.inventaire.compter(id) == avant - 1 and _heros.effets.en_cours() == [id],
		"Alt + %d : %s, seule en cours" % [rang + 1, id])
	return id


func _a_l_ecran(id: String) -> bool:
	return _barre.visible and _barre._voiles.keys() == [id] and _barre._voiles[id].is_visible_in_tree() \
		and _barre.rangee.get_child_count() == 1


func _boire_et_voir(ou: String) -> void:
	var id := await _boire()
	var champ: String = CHAMPS.get(id, "")
	_verifier(_a_l_ecran(id) and (champ == "" or _heros.effets.facteur(champ) != 1.0), "%s : %s agit et se voit" % [ou, id])
	var attendu: float = _heros.effets.restant(id)
	await _secondes(attendu - 0.5)
	_verifier(_heros.effets.en_cours() == [id], "%s : encore là une demi-seconde avant la fin" % ou)
	await _secondes(1.0)
	_verifier(_heros.effets.en_cours().is_empty() and _barre.rangee.get_child_count() == 0
		and (champ == "" or _heros.effets.facteur(champ) == 1.0), "%s : finie au bout de %d s, l'icône part" % [ou, DUREE])


func _la_mort() -> void:
	var id := await _boire()
	_heros.invulnerable = false
	_heros.definir_pv(0)
	await _secondes(0.2)
	_verifier(_heros.effets.en_cours().is_empty(), "mourir pendant le combat arrête l'effet (%s)" % id)
