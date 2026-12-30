extends "res://scripts/test_boss_final_foudre.gd"
## =============================================================================
## test_chevalier_foudre.gd — Le nouveau corps de la Foudre ne change que l'allure
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chevalier_foudre.gd
## Mêmes tailles, mêmes zones, mêmes délais qu'avec l'ancien corps ; des gestes calés sur
## les annonces ; et rien de nouveau sur la carte de jeu ni sur Jeanzantest.
## Les outils viennent de test_boss_final_foudre.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Elementaire := preload("res://scripts/boss_final/foudre/elementaire.gd")
const CORPS := "res://assets/boss_final/foudre/chevalier.glb"
const GESTES := ["attente", "garde", "course", "coupe", "appel", "plongeon", "a_terre"]
## Ce qui se touche, relevé avec l'ancien corps (#555) : [charge, hauteur, rayon].
const TOUCHE := [[Formes.RIEN, 4.5, 1.4], [Formes.UN, 2.8, 0.871], [Formes.ZERO, 2.8, 0.871]]


func _lancer() -> void:
	print("=== Le chevalier sans tête ===")
	Catalogue.choisir_reglages("essai")
	seed(7)
	await _preparer()
	_le_modele()
	_ce_qui_se_touche()
	await _les_gestes()
	await _a_terre_puis_debout()
	await _les_morceaux()
	await _le_lien()
	await _le_journal()
	await _les_autres_cartes()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_modele() -> void:
	var corps: Node3D = _p.elementaire
	var gestes: AnimationPlayer = corps._animations
	_verifier(gestes != null and GESTES.all(gestes.has_animation), "ses sept gestes sont là")
	_verifier(GESTES.all(func(nom: String) -> bool:
		return (gestes.get_animation(nom).loop_mode == Animation.LOOP_LINEAR) == (nom in Elementaire.EN_BOUCLE)), "les poses bouclent, les coups non")
	var triangles := 0
	var sans_matiere := 0
	for maille: MeshInstance3D in corps.apparence.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			triangles += maille.mesh.surface_get_array_index_len(i) / 3
			sans_matiere += int(maille.get_surface_override_material(i) == null)
	_verifier(triangles > 5000 and triangles < 30000, "un corps léger : %d triangles" % triangles)
	_verifier(sans_matiere == 0, "chaque pièce a sa matière")
	_verifier(FileAccess.file_exists("res://assets/boss_final/foudre/License-chevalier.txt")
		and FileAccess.get_file_as_string("res://assets/CREDITS.md").contains("MZAK3D"), "son auteur est cité")


func _ce_qui_se_touche() -> void:
	for cas: Array in TOUCHE:
		var corps := Elementaire.new(cas[0], 1)
		_monde.add_child(corps)
		var forme: CapsuleShape3D = (corps.get_node("Forme") as CollisionShape3D).shape
		_verifier(absf(corps.taille - cas[1]) < 0.01 and absf(corps.rayon_corps - cas[2]) < 0.01 and absf(forme.height - cas[1]) < 0.01 and absf(forme.radius - cas[2]) < 0.01,
			"charge %d : %.1f m de haut, %.2f m de rayon, comme avant" % [cas[0], corps.taille, corps.rayon_corps])
		corps.free()
	var r := Formes.reglages()
	_verifier([r["attaques"]["annonce_s"], r["eclairs_du_ciel"]["annonce_s"], r["mur"]["annonce_s"]].all(func(s: float) -> bool: return s == 2.5),
		"boule, éclair et plongeon : toujours annoncés 2,5 s avant")


## Le coup part à l'instant de l'attaque, à deux images près.
func _les_gestes() -> void:
	var corps: Node3D = _p.elementaire
	var gestes: AnimationPlayer = corps._animations
	for nom: String in ["coupe", "appel", "plongeon"]:
		var cle := float(Formes.reglages()["elementaire"]["coup_a_s"][nom])
		_verifier(cle > 0.0 and cle < gestes.get_animation(nom).length, "%s : son coup est dans le geste" % nom)
		corps.geste(nom, 2.5)
		var passe := 0.0
		while passe < 4.0 and gestes.current_animation == nom and gestes.current_animation_position < cle:
			await process_frame
			passe += 1.0 / 60.0
		_verifier(absf(passe - 2.5) < 0.06, "%s : le coup part à %.2f s pour 2,50 annoncées" % [nom, passe])
		await _secondes(2.0)
		_verifier(gestes.current_animation == "attente", "%s : puis il reprend sa pose" % nom)
	_p.commencer_phase(1)
	_p.phase._suite = []
	_p.phase.aller_a(1)
	await _secondes(0.2)
	_p.attaques.lancer("boule", corps, _joueur)
	var boule: Node3D = _p.attaques.boules()[0]
	_verifier(gestes.current_animation == "coupe", "la boule : son épée se lève")
	var depart := boule.global_position
	while is_instance_valid(boule) and boule.global_position == depart:
		await process_frame
	_verifier(absf(gestes.current_animation_position - 0.75) < 0.06, "et retombe quand elle part (%.2f s dans le geste)" % gestes.current_animation_position)
	_p.attaques.effacer()


func _a_terre_puis_debout() -> void:
	var corps: Node3D = _p.elementaire
	corps.tomber(_p.arene.to_global(Vector3(0.0, 0.0, 2.0)))
	await _secondes(0.5)
	_verifier(corps.touchable and corps._animations.current_animation == "a_terre", "à terre : un genou au sol, on peut le frapper")
	corps.geste("coupe", 1.0)
	_verifier(corps._animations.current_animation == "a_terre", "à terre, il ne lance rien")
	corps.se_relever()
	await _secondes(0.5)
	_verifier(not corps.touchable and corps._animations.current_animation == "attente", "relevé : de nouveau intouchable")


func _les_morceaux() -> void:
	await _preparer()
	_p.commencer_phase(2)
	_p.phase._chasser()
	_p.phase._suite = []
	_poser(_en(0.0, 14.0))
	await _secondes(1.0)
	var teintes := {}
	var courent := 0
	for morceau: Node3D in _p.phase.morceaux:
		teintes[morceau.charge] = morceau._matiere.get_shader_parameter("teinte")
		courent += int(morceau._animations.current_animation == "course")
		_verifier(morceau._animations.current_animation in ["course", "garde"], "morceau %d : il court ou se tient en garde" % morceau.charge)
	_verifier(teintes.size() == 2 and teintes[Formes.UN] != teintes[Formes.ZERO], "les deux charges n'ont pas la même couleur")
	_verifier(courent > 0 or _p.phase.morceaux.all(func(m: Node3D) -> bool: return m._allure < 2.0), "ceux qui poursuivent courent (%d)" % courent)


## La foudre qui dit « un dash, maintenant » relie les deux contraires, et eux seuls.
func _le_lien() -> void:
	var phase: Node3D = _p.phase
	var centre: Vector3 = _p.arene.global_position
	phase.set_physics_process(false)
	for morceau: Node3D in phase.morceaux:
		morceau.global_position = centre + Vector3(10.0 if morceau.charge == Formes.UN else -10.0, 0.0, 0.0)
	phase._dessiner()
	_verifier(not phase._lien.visible, "loin l'un de l'autre : aucun lien")
	var deux := [phase.morceaux[0], phase.morceaux[2]]
	deux[0].global_position = centre + Vector3(1.0, 0.0, 0.0)
	deux[1].global_position = centre + Vector3(-1.0, 0.0, 0.0)
	phase._dessiner()
	# Sa boîte dit d'où à où il va : sans écran, Godot ne garde pas la place des arcs.
	var boite: AABB = phase._lien.custom_aabb.grow(-2.0)
	_verifier(phase._lien.visible and is_equal_approx(boite.size.x, 2.0), "deux contraires à 2 m : la foudre les relie")
	phase.set_physics_process(true)
	await _secondes(0.1)


## Chaque attaque lancée laisse sa ligne, au nom de la punition qu'elle donne.
func _le_journal() -> void:
	var debug: Node = root.get_node("Debug")
	var avant: Variant = debug._modules.get("sorts")
	var espion := Espion.new()
	debug._modules["sorts"] = espion
	await _preparer()
	_p.commencer_phase(1)
	_p.phase._suite = []
	_p.phase.aller_a(1)
	_p.attaques.lancer("boule", _p.elementaire, _joueur)
	_p.attaques.lancer("cases", _p.elementaire, _joueur)
	_p.ciel.annoncer(_joueur.global_position + Vector3.RIGHT * 2.0)
	for nom: String in ["eau/boule", "terre/case", "foudre/éclair du ciel"]:
		_verifier(espion.lancees.get(nom, 0.0) >= 2.5, "journal : « %s » lancée, avec son annonce" % nom)
	_p._sur_parade(_joueur)
	_verifier(espion.touchees == ["eau/boule"], "journal : une boule parée compte comme arrivée")
	_p.attaques.effacer()
	_p.ciel.effacer()
	_p.commencer_phase(2)
	_p.phase._chasser()
	_verifier(espion.lancees.has("eau/corde") and espion.lancees.has("eau/morceau"), "journal : les cordes, puis la poursuite")
	if avant == null:
		debug._modules.erase("sorts")
	else:
		debug._modules["sorts"] = avant
	espion.free()


## À la place de debug_sorts.gd : retient ce qu'on lui dit.
class Espion extends Node:
	var lancees := {}
	var touchees := []

	func annoncer(_id: String, nom: String, dans_s: float) -> void:
		lancees[nom] = dans_s

	func toucher(_id: String, nom: String) -> void:
		touchees.append(nom)

	func noter_refus(_sort: String, _pourquoi: String, _reste := 0.0) -> void:
		pass

	func noter_coupure(_pourquoi: String) -> void:
		pass

	func noter_effet(_qui, _nom: String, _actif: bool) -> void:
		pass


## Le combat final, et donc ce corps, n'existe que sur la carte d'essai.
func _les_autres_cartes() -> void:
	_lacher_tout()
	_monde.free()
	_monde = null
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif("boss_final"), "carte « %s » : pas de combat final" % carte)
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		for i in 900:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
				break
		await _secondes(1.0)
		var trouves := current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
			return n.scene_file_path == CORPS or n.get_script() == Elementaire)
		_verifier(current_scene != null and trouves.is_empty() and not ResourceLoader.has_cached(CORPS),
			"carte « %s » : ni ce corps ni son modèle en mémoire" % carte)
