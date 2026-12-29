extends SceneTree
## =============================================================================
## test_signe_etourdi.gd — Étourdi, sans étoiles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_signe_etourdi.gd
## Carte d'essai : il titube, et rien ne flotte au-dessus de lui. Ailleurs : les étoiles d'avant.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const PLACE := Vector3(0.0, 300.0, 0.0)

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Étourdi, sans étoiles ===")
	await _ouvrir("jeu")
	await _avec_des_etoiles("carte de jeu")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	await _avec_des_etoiles("une carte qui hérite de la carte d'essai")
	CarteHeritiere.ranger()
	await _ouvrir("essai")
	_donnees()
	await _un_squelette()
	await _le_heros()
	await _un_corps_a_part()
	await _un_corps_qui_a_son_geste()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	await process_frame
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	await _secondes(0.5)
	_joueur = _scene.find_child("Player", true, false)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(100.0, 1.0, 100.0)
	sol.add_child(forme)
	sol.position = PLACE - Vector3(0.0, 0.5, 0.0)
	_scene.add_child(sol)
	_joueur.global_position = PLACE + Vector3.UP * 0.05
	await _secondes(0.3)


func _poser(id := "squelette_guerrier") -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.position = PLACE + Vector3(0.0, 0.05, 6.0)
	_scene.add_child(e)
	e.vitesse = 0.001
	e.portee_attaque = 0.0
	return e


func _etoiles(ou: Node) -> int:
	return ou.find_children("*", "Label3D", true, false).filter(func(l: Label3D) -> bool: return l.text.contains("★") and l.is_visible_in_tree()).size()


func _avec_des_etoiles(ou: String) -> void:
	print("-- %s : rien ne change --" % ou)
	Etourdissement.appliquer(_joueur, 1.0)
	await _secondes(0.1)
	var etat := _joueur.get_node(Etourdissement.NOM)
	_verifier(not SigneEtourdi.actif() and etat.se_voit() and _etoiles(_joueur) == 3, "le héros garde ses étoiles")
	_verifier(etat._texte.text.ends_with(" s") and etat._jauge == null and etat._vue == null and not _joueur.has_node(SigneEtourdi.NOM), "et ses secondes écrites, sans vue troublée")
	await _secondes(1.1)
	_verifier(_etoiles(_joueur) == 0, "elles partent à la fin")


func _donnees() -> void:
	print("-- Les réglages --")
	var r := SigneEtourdi.reglages()
	for famille: String in r["familles"]:
		_verifier(r["matieres"].has(r["familles"][famille]), "%s : sa matière existe" % famille)


# La tête, telle que le dernier retoucheur de pose l'a laissée.
func _un_squelette() -> void:
	print("-- Un squelette --")
	var e := _poser()
	await _secondes(0.3)
	e.etourdir(1.5)
	await _secondes(0.5)
	var signe := SigneEtourdi.de(e)
	_verifier(signe != null and _etoiles(e) == 0, "étourdi : aucune étoile")
	if signe == null:
		return
	_verifier(signe.matiere == "os", "sa matière : os")
	_verifier(signe._tombe.all(func(p: CPUParticles3D) -> bool: return p.emitting) and signe._souffle.emitting, "des éclats tombent, son souffle se voit")
	_verifier(signe._souffle.mesh.material is ShaderMaterial, "la fumée passe par particule_douce.gdshader : ni carrés, ni fond noir")
	var tete: float = signe._sonne.ou_est_la_tete().y
	var debout: float = (signe._sonne.get_skeleton().global_transform
		* signe._sonne.get_skeleton().get_bone_global_pose(signe._sonne.tete)).origin.y
	_verifier(signe._sonne.active and signe._sonne.force > 0.95 and tete < debout, "sa tête et son buste penchent (%.2f m au lieu de %.2f)" % [tete, debout])
	_verifier(_au_dessus(signe, e).is_empty(), "rien ne flotte au-dessus de sa tête %s" % [_au_dessus(signe, e)])
	var avant: float = signe.part()
	await _secondes(0.6)
	_verifier(avant > 0.6 and avant < 0.72 and absf(signe._sonne.part - 0.4 / 1.5) < 0.05, "il relève la tête au rythme du temps qui reste (%.2f puis %.2f)" % [avant, signe._sonne.part])
	_verifier(signe._tombe.all(func(p: CPUParticles3D) -> bool: return not p.emitting) and signe._souffle.emitting, "bientôt repris : plus rien ne tombe, il souffle encore")
	e.etourdir(1.5)  # la moitié : 0,75 s
	await _secondes(0.05)
	_verifier(signe.part() > 0.9 and signe._tombe[0].emitting, "étourdi de nouveau : tout recommence")
	await _secondes(0.9)
	_verifier(SigneEtourdi.de(e) == null and not signe._sonne.active and absf(e.modele_racine.rotation.z) < 0.001, "repris : debout")
	await _secondes(2.0)
	_verifier(not signe.visible and not signe.is_processing(), "les derniers éclats sont tombés, plus rien ne tourne")
	e.queue_free()
	await _secondes(0.1)


# Ce qu'il montre plus haut que le crâne : seules ses particules partent de la tête.
func _au_dessus(signe: Node3D, corps: Node3D) -> Array:
	var barre: Node3D = corps.get_node("BarreVie")
	return signe.find_children("*", "GeometryInstance3D", true, false).filter(func(n: GeometryInstance3D) -> bool:
		return not n is CPUParticles3D or n.global_position.y > barre.global_position.y).map(func(n: Node) -> String: return n.name)


func _le_heros() -> void:
	print("-- Le héros --")
	Etourdissement.appliquer(_joueur, 0.8)
	await _secondes(0.4)
	var etat := _joueur.get_node(Etourdissement.NOM)
	var signe := SigneEtourdi.de(_joueur)
	_verifier(signe != null and signe._sonne != null and signe._sonne.active and _etoiles(_joueur) == 0, "debout, il titube, sans étoiles")
	_verifier(etat._calque.visible and etat._texte.text == "Étourdi" and absf(etat._jauge.value - 0.5) < 0.08, "« Étourdi », et sa jauge à moitié (%.2f)" % etat._jauge.value)
	var trouble: float = etat._vue._matiere.get_shader_parameter("force")
	_verifier(etat._vue.visible and etat._vue.layer < etat._calque.layer and trouble > 0.2 and trouble <= 1.0, "sa vue se brouille, sous les barres et les sorts (%.2f)" % trouble)
	await _secondes(0.6)
	_verifier(SigneEtourdi.de(_joueur) == null and not etat._calque.visible and not etat._vue.visible, "repris : plus rien, la vue est nette")
	Etourdissement.appliquer(_joueur, 3.0)
	await _secondes(1.6)
	signe = SigneEtourdi.de(_joueur)
	var bouche: Vector3 = signe._bouche() if signe != null else Vector3.INF
	_verifier(bouche.distance_to(_joueur.global_position) < 2.0 and bouche.y - _joueur.global_position.y < 0.9, "tombé : la poussière part de sa tête, au sol (%.2f m)" % (bouche.y - _joueur.global_position.y))
	Etourdissement.lever(_joueur)
	await _secondes(0.1)
	_verifier(SigneEtourdi.de(_joueur) == null, "relevé plus tôt : fini aussi")


func _un_corps_a_part() -> void:
	print("-- Un corps sans squelette, avec sa matière --")
	var corps := Node3D.new()
	_scene.add_child(corps)
	corps.global_position = PLACE + Vector3(8.0, 0.0, 0.0)
	SigneEtourdi.montrer(corps, 0.5, {"matiere": "sable", "ampleur": 3.0, "bouche": func() -> Vector3: return PLACE + Vector3(8.0, 5.0, 0.0)})
	await _secondes(0.2)
	var signe := SigneEtourdi.de(corps)
	_verifier(signe != null and signe.matiere == "sable" and signe.global_position.y > PLACE.y + 4.9, "du sable, d'où il le demande")
	await _secondes(0.5)
	_verifier(SigneEtourdi.de(corps) == null, "il finit tout seul")
	corps.queue_free()


# L'éléphant fait lui-même son geste : ni balance, ni os, mais tout le reste.
func _un_corps_qui_a_son_geste() -> void:
	print("-- Un ennemi qui joue son propre geste --")
	var e := _poser()
	await _secondes(0.3)
	var options := {"modele": null, "squelette": null, "matiere": "pierre", "ampleur": 3.0,
		"bouche": func() -> Vector3: return e.global_position + Vector3.UP * 4.0}
	SigneEtourdi.montrer(e, 1.0, options)
	await _secondes(0.5)
	var signe := SigneEtourdi.de(e)
	_verifier(signe != null and signe._sonne == null and e.modele_racine.rotation.z == 0.0, "rien ne penche son corps")
	_verifier(signe != null and signe.matiere == "pierre" and signe._tombe[0].emitting, "des éclats de pierre tombent de son front")
	options["matiere"] = "terre"
	SigneEtourdi.montrer(e, 1.0, options)
	await _secondes(0.1)
	signe = SigneEtourdi.de(e)
	_verifier(signe != null and signe.matiere == "terre" and e.find_children("SigneEtourdi*", "", false, false).size() == 1, "étourdi de nouveau, contre autre chose : la matière change")
	SigneEtourdi.finir(e)
	e.queue_free()
	await _secondes(0.1)
