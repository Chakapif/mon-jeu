extends SceneTree
## L'arme qui frappe seule (carte d'essai).
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coup_automatique.gd

const Etourdissement := preload("res://scripts/etourdissement.gd")
const BancCombat := preload("res://scripts/banc_combat.gd")
const ESSAI := "res://scenes/essai.tscn"
const JEU := "res://scenes/main.tscn"
const PLAINE := Vector3(30, 0, -20)

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ciblage: Node
var _pivot: Node3D
var _ennemi: CharacterBody3D
var _echecs := 0
var _coups := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	await _charger(JEU)
	_verifier(not _combat.has_node("CoupAutomatique"), "carte de jeu : pas d'arme qui frappe seule")
	BancCombat.rythme_d_avant(root)  # le nouveau : test_combats_dynamiques.gd
	await _charger(ESSAI)
	var auto: Node = _combat.get_node("CoupAutomatique")
	var coup := _coup("auto_attaque_degats")

	print("-- 20 s --")
	await _face(1.8)
	var pv := _pv()
	var mana: int = _combat.stats.mana_courante
	await _images(1200)
	_verifier(_coups >= 20 and _coups <= 21 and pv - _pv() == _coups * coup
		and _combat.stats.mana_courante >= mana,
		"à portée : %d coups, %d dégâts, sans mana" % [_coups, pv - _pv()])
	_verifier(await _compter(600, 8.0) == 0, "hors de portée : rien")
	_ciblage.choisir(null)
	_verifier(await _compter(600, 1.8, false) == 0, "sans cible : rien")
	_verifier(await _compter(600, -1.8) == 0, "de dos : rien")

	print("-- En marchant --")
	await _face(1.8)
	_coups = 0
	Input.action_press("avancer")
	for i in 600:
		# La cible recule avec lui.
		_poser(_ennemi, _joueur.global_position + _joueur.devant() * 1.8)
		await physics_frame
	Input.action_release("avancer")
	_verifier(_coups >= 10, "en marchant 10 s : %d coups" % _coups)

	print("-- Étourdi --")
	await _face(1.8)
	Etourdissement.appliquer(_joueur, 5.0)
	_coups = 0
	await _images(270)
	_verifier(_coups == 0, "étourdi : %d coup" % _coups)
	await _images(120)
	_verifier(_coups >= 1, "ensuite il reprend")

	print("-- Pendant les sorts --")
	for id in ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre", "dash"]:
		await _face(1.8)
		_auto()._attente = 0.3  # un coup tombe dû pendant le geste
		_coups = 0
		var parti: bool = _combat.lancer(id)
		var pendant := false
		var images := 0
		while _combat.en_action() and images < 300:
			var avant := _coups
			await physics_frame
			images += 1
			if _combat.en_action() and _coups > avant and auto._impact < 0.0 and images > 30:
				pendant = true
		_poser(_ennemi, _joueur.global_position + _joueur.devant() * 1.8)
		await _images(40)
		_verifier(parti and not pendant and _coups >= 1, "%s : lancé, le coup suit (%d)" % [id, _coups])
	await _face(1.8)
	_auto()._attente = 0.0
	await _images(2)
	_verifier(_combat.lancer("coup_puissant"), "le coup automatique ne bloque pas un sort")

	print("-- Avec un arc --")
	var joueur := root.get_node("Joueur")
	var arme_avant: String = joueur.personnage.equipement.obtenir("arme")
	joueur.inventaire.ajouter("arc", 1)
	joueur.equiper("arme", "arc")
	coup = _coup("auto_attaque_degats_distance")
	await _a_vue(8.0)
	pv = _pv()
	await _images(600)
	var tires := pv - _pv()
	_verifier(tires == 5 * coup,
		"tir simple à 8 m en 10 s, une flèche toutes les 2 s : %d dégâts par flèches de %d" % [tires, coup])
	_verifier(await _sans_cible() == 0 and _pv() == _ennemi.personnage.obtenir_pv_max(),
		"sans cible : aucune flèche")
	await _a_vue(8.0)
	await _images(60)
	_auto()._attente = 0.0
	pv = _pv()
	await _images(2)  # le geste du tir simple est parti, pas encore la flèche
	_auto()._attente = 30.0
	_verifier(_combat.lancer("coup_puissant"), "la touche 1 donne le tir puissant")
	await _images(90)
	_verifier(pv - _pv() == coup + joueur.personnage.degats_de(
		Catalogue.obtenir_capacite("tir_puissant")["degats"], _combat.bonus_degats),
		"tir puissant et la flèche partie avant lui : %d" % (pv - _pv()))
	await _a_vue(8.0)
	_auto()._attente = 30.0
	_verifier(_combat.lancer("blocage") and _combat.bouclier_leve(), "la touche 2 reste le bouclier")
	_auto()._attente = 0.0
	pv = _pv()
	await _images(90)
	_verifier(pv == _pv(), "bouclier levé : aucune flèche")
	await _images(60)
	if arme_avant == "":
		joueur.desequiper("arme")
	else:
		joueur.equiper("arme", arme_avant)

	print("-- Niveau et mort --")
	var perso: Personnage = root.get_node("Joueur").personnage
	perso.gagner_niveaux(9)
	await _face(1.8)
	_coups = 0
	pv = _pv()
	await _images(30)
	_verifier(pv - _pv() == 63 + roundi(33 * _combat.bonus_degats / 30.0), "niveau 10 : %d" % (pv - _pv()))
	await _tester_rythme()
	await _tester_cible_retiree()
	_combat.tuer()
	_verifier(await _compter(60, 1.8) == 0, "mort : rien")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Ce que l'arme retire seule, au niveau du moment.
func _coup(reglage: String) -> int:
	return root.get_node("Joueur").personnage.degats_de(int(Catalogue.reglage(reglage)), _combat.bonus_degats)


# Le rythme dépend de l'arme en main (reglages.json).
func _tester_rythme() -> void:
	print("-- Rythme selon l'arme --")
	var joueur := root.get_node("Joueur")
	for cas in [["epee", 1.0], ["baton", 1.0], ["arc", 2.0], ["arbalete", 2.0]]:
		joueur.inventaire.ajouter(cas[0], 1)
		joueur.equiper("arme", cas[0])
		await _face(1.8)
		await _images(3)  # le coup est parti
		var attente: float = _auto()._attente
		_verifier(absf(attente - cas[1]) < 0.1, "%s : un coup toutes les %.0f s (reste %.2f s)"
			% [cas[0], cas[1], attente])
	joueur.desequiper("arme")


# Le combat garde en mémoire la dernière cible d'une capacité. Morte puis
# libérée, elle ne doit rien bloquer.
func _tester_cible_retiree() -> void:
	print("-- Cible retirée du jeu --")
	var joueur := root.get_node("Joueur")
	joueur.inventaire.ajouter("arc", 1)
	joueur.equiper("arme", "arc")
	await _a_vue(8.0)
	_auto()._attente = 30.0
	var premiere := await _renfort(6.0)
	_ciblage.choisir(premiere)
	_verifier(_combat.lancer("coup_puissant") and _combat._cible == premiere, "un tir sur la première cible")
	await _images(60)
	premiere.subir_degats(1000000)
	_verifier(not premiere.est_vivant(), "elle meurt")
	premiere.queue_free()
	await _images(3)
	_verifier(not is_instance_valid(premiere) and _combat._cible == null, "retirée du jeu : le combat l'a oubliée")
	_rendre_solide()
	_ciblage.attaquer(_ennemi)
	_auto()._attente = 0.0
	var pv := _pv()
	await _images(330)
	var fleche := _coup("auto_attaque_degats_distance")
	_verifier(pv - _pv() == 3 * fleche, "la suivante reçoit 3 flèches en 5,5 s : %d dégâts" % (pv - _pv()))

	# Même défaut pendant une incantation : la boule partait tout droit.
	await _a_vue(8.0)
	_auto()._attente = 30.0
	var seconde := await _renfort(6.0)
	_ciblage.choisir(seconde)
	_verifier(_combat.lancer("boule_de_feu") and _combat.incante(), "une boule de feu s'incante")
	await _images(20)
	seconde.free()
	var parties := [0]
	var noter := func(_capacite: Dictionary) -> void: parties[0] += 1
	_combat.capacite_lancee.connect(noter)
	await _images(120)
	_combat.capacite_lancee.disconnect(noter)
	_verifier(parties[0] == 0 and not _combat.incante(), "cible retirée : l'incantation s'arrête, rien ne part")
	joueur.desequiper("arme")


# Un ennemi de plus, immobile, à [param ecart] devant le héros.
func _renfort(ecart: float) -> Node3D:
	var e: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = "squelette_guerrier"
	_scene.add_child(e)
	e.set_physics_process(false)
	_poser(e, _joueur.global_position + _joueur.devant() * ecart)
	await _images(3)
	return e


func _auto() -> Node:
	return _combat.get_node("CoupAutomatique")


# Remet à neuf, pose l'ennemi à [param ecart] devant (négatif : derrière) et
# l'attaque, comme un clic droit.
func _face(ecart: float, viser := true) -> void:
	_neuf()
	await _placer_joueur(PLAINE)
	_poser(_ennemi, _joueur.global_position + _joueur.devant() * ecart)
	await _images(2)
	if viser:
		_ciblage.attaquer(_ennemi)
	_auto()._attente = 0.0


# Comme _face, à un endroit dégagé : un arbre entre les deux arrête la flèche.
func _a_vue(ecart: float) -> void:
	await _face(ecart)
	for i in 24:
		if _combat._en_vue(_ennemi):
			break
		var lieu := PLAINE + Vector3(10.0, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 8.0) * (1 + i / 8)
		await _placer_joueur(lieu)
		_poser(_ennemi, _joueur.global_position + _joueur.devant() * ecart)
		await _images(2)
	_ciblage.attaquer(_ennemi)
	_auto()._attente = 0.0
	print("     vue dégagée : ", _combat._en_vue(_ennemi), " depuis ", _joueur.global_position)


func _sans_cible() -> int:
	_ciblage.choisir(null)
	_neuf()
	_coups = 0
	await _images(300)
	return _coups


func _compter(images: int, ecart: float, viser := true) -> int:
	await _face(ecart, viser)
	_coups = 0
	await _images(images)
	return _coups


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _charger(chemin: String) -> void:
	if _scene != null:
		_scene.free()
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_ciblage = _joueur.get_node("Ciblage")
	_pivot = _joueur.get_node("CameraPivot")
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	_ennemi = _scene.get_node("Ennemis").get_child(0)
	_rendre_solide()
	var auto := _combat.get_node_or_null("CoupAutomatique")
	if auto != null:
		auto.frappe.connect(func(_c, _d) -> void: _coups += 1)
	await _placer_joueur(PLAINE)


func _placer_joueur(lieu: Vector3) -> void:
	_joueur.global_position = _sol(lieu) + Vector3(0, 0.1, 0)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _images(20)


func _rayon_sol(lieu: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(lieu.x, 60, lieu.z), Vector3(lieu.x, -30, lieu.z), 1)
	if _joueur != null:
		q.exclude = [_joueur.get_rid()]
	return root.world_3d.direct_space_state.intersect_ray(q)


func _sol(lieu: Vector3) -> Vector3:
	var h := _rayon_sol(lieu)
	return lieu if h.is_empty() else h.position


func _poser(e: Node3D, lieu: Vector3) -> void:
	e.global_position = _sol(lieu)
	e.reset_physics_interpolation()


## Remet tout à neuf entre deux essais.
func _neuf() -> void:
	_combat.interrompre()
	_combat._recharges.clear()
	_rendre_solide()
	root.get_node("Joueur").personnage.restaurer_tout()
	call_group("projectiles_joueur", "queue_free")


# La cible des essais ne meurt pas. À refaire quand le héros change de niveau : la
# vie d'un squelette le suit.
func _rendre_solide() -> void:
	_ennemi.personnage.definir_pv_max(100000)
	_ennemi.personnage.definir_pv(100000)


func _pv() -> int:
	return _ennemi.personnage.obtenir_pv()


