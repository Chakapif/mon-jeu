extends SceneTree
## =============================================================================
## test_siege_commande.gd — /siege : un bouton par moment du siège en deux temps
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_siege_commande.gd
## Par la table des commandes, comme au chat : mercenaires, vague 1, 5, 10, repli, gorge.
## Le héros reste loin, l'horloge avance à la main. N'écrit que dans un fichier à lui.

const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Siege := preload("res://scripts/siege_deux_temps/siege_deux_temps.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CHEMIN := "user://test_siege_commande.json"
const LOIN := Vector3(-90.0, 1.0, -20.0)

var _echecs := 0
var _horloge: Node
var _seule: Node
var _siege: Node
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break


func _noter(ligne: String) -> void:
	if ligne.begins_with("[siège] "):
		_journal.append(ligne.trim_prefix("[siège] "))


func _au_journal(debut: String) -> bool:
	return _journal.any(func(l: String) -> bool: return l.begins_with(debut))


func _dit(ligne: String) -> String:
	var texte := Commandes.executer(ligne)
	print("  %s -> %s" % [ligne, texte])
	return texte


# La vague appelée arrive : l'horloge avance jusqu'à elle.
func _jusqu_a_la_vague() -> void:
	for i in 2000:
		if _horloge.etat("vagues") == Horloge.LA:
			break
		_horloge.avancer(0.5)
		if i % 20 == 0:
			await physics_frame
	for i in 10:
		await physics_frame


# Elle finit, comme battue : on est de nouveau entre deux vagues.
func _finir_la_vague() -> void:
	_horloge.finir("vagues")
	for i in 400:
		if _horloge.etat("vagues") == Horloge.ATTENTE:
			break
		_horloge.avancer(0.5)
		await physics_frame
	for i in 5:
		await physics_frame


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	root.get_node("Debug").ligne_notee.connect(_noter)
	Horloge.imposee = 1  # sous un outil, l'horloge refuserait l'appel
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _aller(Cartes.CARTES["essai"]["scene"])
	root.get_node("Joueur").personnage.immortel = true
	var corps: CharacterBody3D = current_scene.get_node("Player")
	_horloge = get_first_node_in_group("horloge_du_monde")
	_seule = current_scene.get_node("Vagues/VagueSeule")
	_siege = get_first_node_in_group(Siege.GROUPE)
	for i in 20:
		await physics_frame
	_horloge.memoire["evenements"]["dragons"]["quand_s"] = 1000000.0
	corps.velocity = Vector3.ZERO
	corps.global_position = LOIN
	corps.reset_physics_interpolation()

	print("\n-- La commande et ses boutons --")
	var aide: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/chat_lisible.json"))
	var boutons: Array = aide["boutons"].get("siege", []).map(func(b: Dictionary) -> String: return b["suite"])
	_verifier(Commandes.existe("siege") and aide["commandes"].has("siege"), "/siege existe sur la carte d'essai")
	_verifier(["mercenaires", "vague 1", "vague 5", "vague 10", "repli", "gorge"].all(func(s: String) -> bool: return s in boutons),
		"un bouton par moment %s" % [boutons])
	_verifier(_dit("/siege").begins_with("Le siège n'a pas commencé"), "/siege dit où il en est : il attend")
	_verifier(_siege.etape() == Siege.ATTENTE, "/siege seul ne le commence pas")
	_verifier(_dit("/siege n_importe").begins_with("Usage"), "un mot inconnu donne l'usage")

	print("\n-- Les mercenaires --")
	var sac = root.get_node("Joueur").inventaire
	var pieces: int = sac.pieces
	_dit("/siege mercenaires")
	_verifier(_siege.compagnie.debout().size() == 5 and sac.pieces == pieces, "cinq mercenaires, sans payer")
	_verifier(_siege.premier_temps() and _au_journal("le siège commence (/siege mercenaires)"), "et le siège commence")
	_verifier(_au_journal("mercenaires : cinq mercenaires recrutés sans payer"), "le journal le dit")

	print("\n-- Vague 1, 5 --")
	for n: int in [1, 5]:
		var texte := _dit("/siege vague %d" % n)
		_verifier(texte.begins_with("La vague %d sur 10 s'annonce" % n), "/siege vague %d l'appelle" % n)
		_verifier(_dit("/siege vague %d" % n).begins_with("Une vague est déjà en route"), "pas deux à la fois")
		await _jusqu_a_la_vague()
		_verifier(_siege.vague() == n and _seule.numero() - int(_siege._fiche["memoire"]["avant"]) == n,
			"c'est la vague %d du siège (numéro %d)" % [n, _seule.numero()])
		_verifier(_au_journal("vague %d sur 10 : elle est là" % n) and _au_journal("pour essayer : la vague %d sur 10" % n),
			"le journal le dit")
		await _finir_la_vague()
	_verifier(_siege.etape() == Siege.VAGUES and _siege.entre_deux_vagues(), "toujours le premier temps")

	print("\n-- Vague 10 : la porte cède --")
	_dit("/siege vague 10")
	await _jusqu_a_la_vague()
	var chateau := get_first_node_in_group("chateau_cassable")
	_verifier(_siege.vague() == 10 and _siege.etape() == Siege.REPLI and chateau.portes["GrandePorte"].est_perce(),
		"la dixième est là, la grande porte cède")
	await _finir_la_vague()

	print("\n-- Repli, puis de nouveau une vague --")
	_verifier(_dit("/siege repli").begins_with("La porte a cédé") and _siege.get_node_or_null("Repli") != null,
		"/siege repli : le feu du repli brûle")
	_dit("/siege vague 5")
	await physics_frame  # le feu s'en va à l'image suivante
	_verifier(_siege.etape() == Siege.VAGUES and _siege.vague() == 5 and _siege.get_node_or_null("Repli") == null,
		"/siege vague 5 reprend le siège, le feu s'éteint")
	await _jusqu_a_la_vague()
	await _finir_la_vague()

	print("\n-- Gorge --")
	_verifier(_dit("/siege gorge") == "En route vers la gorge.", "/siege gorge : la porte cède et l'on part")
	_verifier(_au_journal("pour essayer : la porte cède sans attendre la dixième"), "le journal le dit")
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["grand_siege"]["scene"]:
			break
	for i in 30:
		await physics_frame
	var arrivee: Node = get_first_node_in_group(&"arrivee_gorge")
	_verifier(arrivee != null and arrivee.emporte["mercenaires"].size() == 5, "on arrive dans la gorge, avec les cinq")
	_verifier(_au_journal("gorge : la nuit est réglée"), "et la nuit est réglée")

	Siege.emporte_en_route = {}
	Horloge.imposee = 0
	root.get_node("Sauvegarde").visite = {}
	root.get_node("Sauvegarde").actif = false
	DirAccess.remove_absolute(CHEMIN)
	print("\n%s (%d échec(s))" % ["TOUT EST BON" if _echecs == 0 else "ÉCHECS", _echecs])
	quit(1 if _echecs > 0 else 0)
