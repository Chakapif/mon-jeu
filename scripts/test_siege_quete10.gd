extends SceneTree
## =============================================================================
## test_siege_quete10.gd — Le siège attend la quête 10 : il ne se joue pas tout seul
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_quete10.gd
## Une partie neuve, le héros loin, le temps accéléré : 75 minutes passent sans que le joueur
## fasse rien. Les vagues qui viennent restent ordinaires, la grande porte tient, rien n'est
## compté. Puis /histoire 10 : le siège attend la fin de l'étape où l'on parle à Roland, puis
## commence, et sa première vague est la vague 1. Ce qui se passait avant : test_siege_quete10_avant.gd.
## N'écrit que dans un fichier à lui, effacé à la fin. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Siege := preload("res://scripts/siege_deux_temps/siege_deux_temps.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN := "user://test_siege_quete10.json"
const LOIN := Vector3(-90.0, 1.0, -20.0)
const DUREE_S := 75.0 * 60.0

var _echecs := 0
var _horloge: Node
var _siege: Node
var _venues := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _avancer(secondes: float, jusqu_a := Callable()) -> float:
	var passe := 0.0
	while passe < secondes and not (jusqu_a.is_valid() and jusqu_a.call()):
		_horloge.avancer(0.5)
		passe += 0.5
		if int(passe * 2.0) % 200 == 0:
			await physics_frame
	return passe


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Horloge.imposee = -1  # l'horloge n'avance qu'à la main
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"] and current_scene.is_node_ready():
			break
	for i in 30:
		await physics_frame
	root.get_node("Joueur").personnage.immortel = true
	var corps: CharacterBody3D = current_scene.get_node("Player")
	corps.velocity = Vector3.ZERO
	corps.global_position = LOIN
	corps.reset_physics_interpolation()
	_horloge = get_first_node_in_group("horloge_du_monde")
	_siege = get_first_node_in_group(Siege.GROUPE)
	_verifier(_horloge != null and _siege != null, "carte d'essai : l'horloge et le siège sont là")
	if _siege == null:
		quit(1)
		return
	_horloge.memoire["evenements"]["dragons"]["quand_s"] = 1000000.0
	_horloge.est_la.connect(func(id: String, _rang: int) -> void: _venues += int(id == "vagues"))

	print("\n-- 75 minutes sans la quête 10 --")
	await _avancer(DUREE_S)
	print("  %d vagues ordinaires sont venues ; siège : %s, vague %d sur %d" % [_venues, _siege.etape(), _siege.vague(), _siege.nombre_de_vagues()])
	_verifier(_venues >= 3, "des vagues sont venues (%d)" % _venues)
	_verifier(not _siege.etape() in [Siege.REPLI, Siege.GORGE], "la grande porte n'a pas cédé pour le siège (étape %s)" % _siege.etape())
	_verifier(_siege.get_node_or_null("Repli") == null, "aucun feu de repli")
	_verifier(_siege.vague() == 0 and not _siege.premier_temps(), "aucune vague n'est comptée pour le siège (%d)" % _siege.vague())
	_verifier(not _horloge.rythmes.has("vagues"), "les vagues gardent leur rythme ordinaire %s" % [_horloge.rythmes])

	print("\n-- La quête 10 commence --")
	var dit := Commandes.executer("/histoire 10")
	print("  /histoire 10 -> %s" % dit)
	for i in 180:
		await physics_frame
	var histoire := root.get_node_or_null("Histoire")
	var quete: String = str(histoire.deroulement.quete_en_cours().get("id", "")) if histoire != null else ""
	_verifier(quete == "10_les_dix_vagues", "la quête 10 est en cours (%s)" % quete)
	_verifier(_siege.etape() == Siege.ATTENTE, "on parle encore à Roland : le siège attend (%s)" % str(histoire.deroulement.etape_en_cours().get("id", "")))
	print("  /histoire_passer -> %s" % Commandes.executer("/histoire_passer"))
	for i in 120:
		await physics_frame
	_verifier(_siege.premier_temps() and _siege.vague() == 0, "le siège commence avec elle, à zéro (%s, %d)" % [_siege.etape(), _siege.vague()])
	_verifier(_horloge.rythmes.get("vagues") == _siege.reglages["entre_s"], "au rythme du siège")
	_horloge.finir("vagues")
	await _avancer(4000.0, func() -> bool: return _horloge.etat("vagues") == Horloge.LA)
	_verifier(_siege.vague() == 1, "sa première vague est la vague 1 du siège (%d)" % _siege.vague())

	Horloge.imposee = 0
	root.get_node("Sauvegarde").actif = false
	DirAccess.remove_absolute(CHEMIN)
	print("\n%s (%d échec(s))" % ["TOUT EST BON" if _echecs == 0 else "ÉCHECS", _echecs])
	quit(1 if _echecs > 0 else 0)
