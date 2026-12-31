extends SceneTree
## =============================================================================
## test_reparer_en_combat.gd — Réparer en plein combat, ce qu'on a, ce qui l'interrompt
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_reparer_en_combat.gd
## Un sol, le héros, une place à réparer (a_reparer.gd) contre trois bûches, un ennemi à
## côté. Sans bois : le texte dit ce qu'on a, en gris, et rien ne se fait. Avec du bois et
## un ennemi à côté, en plein combat : la réparation se fait, en « reparer_s » secondes. Un
## coup reçu l'interrompt, rien n'est dépensé. Puis regeneration.gd : la mana qui baisse
## sans ennemi n'est pas un combat ; un coup donné ou un ennemi qui le vise, si.
## Code 1 si échec.

const AReparer := preload("res://scripts/a_reparer.gd")
const Apparition := preload("res://scripts/apparition.gd")
const HEROS := preload("res://scenes/player.tscn")

var _echecs := 0
var _heros: CharacterBody3D
var _regen: Node
var _lignes: Array[String] = []
var _repare := 0
var _a_reparer := 3


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _dits(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return morceau in l).size()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai")
	var monde := Node3D.new()
	root.add_child(monde)
	current_scene = monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(40, 1, 40)
	forme.shape = boite
	forme.position.y = -0.5
	sol.add_child(forme)
	monde.add_child(sol)
	_heros = HEROS.instantiate()
	monde.add_child(_heros)
	_heros.global_position = Vector3(0, 0.1, 0)
	await _secondes(0.5)
	_heros.set_physics_process(false)
	_regen = _heros.get_node("Regeneration")
	var joueur := root.get_node("Joueur")
	var sac: Inventaire = joueur.inventaire
	var place: Area3D = AReparer.poser(monde, Vector3(0, 0.5, 1.6), Vector3(2.0, 1.0, 0.5), {
		"nom": "la porte d'essai", "objet": "buche", "son": "coupe_bois",
		"combien": func() -> int: return _a_reparer,
		"reparer": func() -> void: _repare += 1})
	var duree := float(Catalogue.reglage("reparer_s"))
	print("-- Sans bois --")
	sac.vider()
	await _secondes(0.2)
	_verifier("(3 bûches, tu en as 0)" in place.texte(), "le texte dit ce qu'on a : « %s »" % place.texte())
	_verifier(place._invite.modulate == AReparer.COULEUR_MANQUE, "en gris, il en manque")
	_verifier(not place.clic_droit() and _repare == 0 and _dits("réparer la porte d'essai refusé") == 1, "rien ne se fait, le journal le dit")

	print("-- Un ennemi à côté, en plein combat --")
	var ennemi: CharacterBody3D = Apparition.creer("squelette_guerrier")
	monde.add_child(ennemi)
	ennemi.global_position = Vector3(1.5, 0.1, -0.5)
	await _secondes(0.1)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED  # il est là, il ne frappe pas
	ennemi.etat = ennemi.Etat.REPOS
	_regen.signaler_combat()
	sac.ajouter("buche", 3)
	await _secondes(0.2)
	_verifier(_regen.en_combat() and place.collision_layer != 0 and "Clic droit : réparer" in place.texte(),
		"en plein combat, on peut cliquer : « %s »" % place.texte())
	_verifier(place._invite.modulate == Color.WHITE, "en blanc, il a ce qu'il faut")
	_verifier(place.clic_droit() and place.en_cours(), "il commence à réparer")
	await _secondes(duree * 0.5)
	_verifier(_repare == 0 and sac.compter("buche") == 3 and "Tu répares" in place.texte(), "ça prend du temps : « %s »" % place.texte())
	await _secondes(duree * 0.5 + 0.3)
	_verifier(_repare == 1 and sac.compter("buche") == 0 and _dits("réparé : la porte d'essai") == 1,
		"réparé en %.1f s, 3 bûches dépensées, au journal" % duree)

	print("-- Un coup reçu l'interrompt --")
	sac.ajouter("buche", 3)
	_verifier(place.clic_droit(), "il recommence")
	await _secondes(duree * 0.4)
	joueur.personnage.modifier_pv(-5)
	await _secondes(0.1)
	_verifier(not place.en_cours() and _dits("interrompu : un coup reçu") == 1, "un coup reçu : interrompu, au journal")
	await _secondes(duree)
	_verifier(_repare == 1 and sac.compter("buche") == 3, "rien n'est réparé, rien n'est dépensé")
	joueur.personnage.restaurer_tout()
	_verifier(place.clic_droit(), "il recommence")
	_heros.global_position += Vector3(3.0, 0, 0)
	await _secondes(0.2)
	_verifier(not place.en_cours() and _dits("interrompu : il a bougé") == 1, "un pas de côté : interrompu")
	_heros.global_position = Vector3(0, 0.1, 0)

	print("-- La mana sans ennemi n'est pas un combat --")
	_regen.avancer_temps(10.0)
	_verifier(not _regen.en_combat(), "au calme")
	joueur.personnage.modifier_mana(-30)  # une forme, un sort lancé dans le vide
	await _secondes(0.5)
	_verifier(not _regen.en_combat(), "la mana baisse, personne ne le vise : toujours au calme")
	joueur.coup_donne.emit(ennemi, "coup_simple", 10, 10, "", false)
	_verifier(_regen.en_combat(), "un coup donné : en combat")
	_regen.avancer_temps(10.0)
	ennemi.process_mode = Node.PROCESS_MODE_INHERIT
	ennemi.etat = ennemi.Etat.POURSUITE
	await _secondes(0.4)
	_verifier(_regen.en_combat(), "un ennemi qui le vise : en combat (état %d)" % ennemi.etat)
	print("RÉPARER EN COMBAT : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)
