extends SceneTree
## =============================================================================
## test_jamais_ecrase.gd — Un grand corps qui descend sur le héros ne l'enfonce jamais dans le sol
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_jamais_ecrase.gd
## Le vrai Talos tombe à genoux, le héros collé à son talon, de tous les côtés : ses pieds restent au
## sol à chaque image, et il repart. Puis le corps visé de chaque autre grand adversaire posé d'un coup
## sur lui. Fabriqué : la chute est demandée au combat, sans attendre sa vie. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const CORPS := {
	"dragon": "res://scripts/dragon_cible.gd",
	"griffon": "res://scripts/boss_final/air/cible_griffon.gd",
	"ver": "res://scripts/boss_final/terre/cible_ver.gd",
	"garlon": "res://scripts/mondes/garlon/cible_garlon.gd",
	"benkei": "res://scripts/mondes/benkei/cible_benkei.gd",
}

var _nb := 0
var _echecs := 0
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(120)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").personnage.immortel = true
	_heros = get_first_node_in_group("joueur")
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	await _les_autres()
	await _un_ennemi()
	await _talos()
	_verifier(_nb >= 6, "tout a été vérifié : %d" % _nb)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _poser(ou: Vector3) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = ou
	_heros.reset_physics_interpolation()


func _repart() -> bool:
	var ici := _heros.global_position
	for k in 8:
		_heros.tourner(angle_difference(_heros.cap, k * TAU / 8.0))
		Input.action_press("avancer")
		await _images(35)
		Input.action_release("avancer")
		if _heros.global_position.distance_to(ici) > 1.5:
			return true
	return false


# Sa plus basse hauteur pendant [param images] images, par rapport à [param sol].
func _plus_bas(sol: float, images: int) -> float:
	var bas := INF
	for i in images:
		await physics_frame
		bas = minf(bas, _heros.global_position.y - sol)
	return bas


func _les_autres() -> void:
	print("\n-- Les corps visés, posés d'un coup sur lui --")
	_poser(Vector3(-30.0, 2.0, 150.0))
	await _images(60)
	var ici := _heros.global_position
	for nom: String in CORPS:
		if not ResourceLoader.exists(CORPS[nom]):
			continue
		var pire := INF
		var pris := 0
		for avant_lui: bool in [true, false]:
			for ecart: Vector3 in [Vector3(0.0, 0.2, 0.0), Vector3(0.4, 0.9, 0.0), Vector3(0.0, 1.6, 0.5)]:
				_poser(ici)
				await _images(10)
				var corps: Node3D = load(CORPS[nom]).new() if nom == "ver" else load(CORPS[nom]).new({"nom": nom, "rayon_corps": 2.0, "famille": "garlon"})
				if nom == "ver":
					corps.touchable = true
				current_scene.add_child(corps)
				if avant_lui:
					current_scene.move_child(corps, 0)
				corps.global_position = ici + Vector3(0.0, 30.0, 0.0)
				await _images(3)
				corps.global_position = ici + ecart
				pire = minf(pire, await _plus_bas(ici.y, 40))
				if not await _repart():
					pris += 1
				corps.queue_free()
				await _images(3)
		_verifier(pire > -0.12 and pris == 0, "%s : ses pieds restent au sol (au plus bas %.2f m), il repart (pris %d fois sur 6)" % [nom, pire, pris])


# Un vrai ennemi, à sa taille puis géant, qui retombe sur lui (un bond, une charge).
func _un_ennemi() -> void:
	print("\n-- Un vrai ennemi retombe sur lui --")
	_poser(Vector3(-30.0, 2.0, 150.0))
	await _images(60)
	var ici := _heros.global_position
	var pire := INF
	var pris := 0
	for taille: float in [1.0, 2.5]:
		for ecart: Vector3 in [Vector3(0.0, 0.3, 0.0), Vector3(0.3, 1.2, 0.0)]:
			_poser(ici)
			await _images(10)
			var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
			ennemi.set("id_pnj", "squelette_guerrier")
			ennemi.position = ici + Vector3.UP * 30.0
			current_scene.add_child(ennemi)
			ennemi.set_physics_process(false)
			ennemi.scale = Vector3.ONE * taille
			await _images(3)
			ennemi.global_position = ici + ecart
			pire = minf(pire, await _plus_bas(ici.y, 40))
			if not await _repart():
				pris += 1
			ennemi.queue_free()
			await _images(3)
	_verifier(pire > -0.12 and pris == 0, "ses pieds restent au sol (au plus bas %.2f m), il repart (pris %d fois sur 4)" % [pire, pris])


func _talos() -> void:
	print("\n-- Talos tombe à genoux, le héros collé à son talon --")
	var passage := PassageMonde.de(_heros)
	passage.partir(_heros, "labyrinthe")
	for i in 1800:
		await physics_frame
		if passage.nom == "labyrinthe" and not passage._en_route:
			break
	await _images(60)
	var talos: Node3D = passage.monde.combat
	talos._commencer()
	await _images(30)
	var pire := INF
	var pris := 0
	for k in 8:
		talos._remettre_a_neuf()
		talos._commencer()
		talos.phase = 1
		talos._ouvrir_le_talon(k % 2, "essai")
		await _images(5)
		var vers := Vector3(cos(k * TAU / 8.0), 0.0, sin(k * TAU / 8.0))
		var cible: Vector3 = talos.cible.global_position
		var la: Vector3 = passage.monde.to_local(cible + vers * 1.4)
		_poser(passage.monde.to_global(talos._sol(Vector2(la.x, la.z))) + Vector3.UP * 0.05)
		await _images(8)
		talos.phase = 2
		talos._a_genoux()
		var ici := _heros.global_position
		if k == 0:
			_verifier(_heros.is_on_floor() and ici.distance_to(cible) < 3.0, "au départ, il est au sol, contre son talon (%s, talon en %s)" % [ici.snappedf(0.1), cible.snappedf(0.1)])
		var bas := await _plus_bas(ici.y, 60 * 4)
		pire = minf(pire, bas)
		if not await _repart():
			pris += 1
	_verifier(pire > -0.12, "de huit côtés, ses pieds restent au sol : au plus bas %.2f m" % pire)
	_verifier(pris == 0, "et il repart à chaque fois (pris %d fois sur 8)" % pris)
	# Déjà à genoux, le clou sort : il s'effondre encore, et le corps qu'on vise passe du talon au bassin.
	pire = INF
	pris = 0
	for k in 16:
		talos._remettre_a_neuf()
		talos._commencer()
		talos.phase = 2
		talos._a_genoux()
		await _images(60 * 3)
		talos._ouvrir_le_talon(2, "essai")
		await _images(5)
		var vers := Vector3(cos(k * TAU / 16.0), 0.0, sin(k * TAU / 16.0))
		var la: Vector3 = passage.monde.to_local(talos.cible.global_position + vers * 1.4)
		_poser(passage.monde.to_global(talos._sol(Vector2(la.x, la.z))) + Vector3.UP * 0.05)
		await _images(8)
		var ici := _heros.global_position
		talos._tomber_sur_un_genou()
		pire = minf(pire, await _plus_bas(ici.y, 60 * 4))
		if not await _repart():
			pris += 1
	_verifier(pire > -0.12, "à genoux, puis effondré, de seize côtés : au plus bas %.2f m" % pire)
	_verifier(pris == 0, "et il repart à chaque fois (pris %d fois sur 16)" % pris)
