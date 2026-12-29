extends SceneTree
## =============================================================================
## test_sicaire.gd — La branche « Sicaire » des talents : plaies, dos, volte, garde
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sicaire.gd
## Sur une plateforme en l'air, loin de tout. `-- --images=dossier` : seulement des photos.

const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const FrappesTalents := preload("res://scripts/frappes_talents.gd")
const CHEMIN := "user://test_sicaire.json"
const SOL := Vector3(0.0, 300.0, 0.0)
const SORTS := ["piqure", "rouvrir_plaies", "volte", "detourner"]


## Tient la place du module de journal (debug_log.gd) et garde ses lignes.
class FauxJournal extends Node:
	var lignes: Array = []

	func info(categorie: String, message: String) -> void:
		if categorie == "sicaire":
			lignes.append(message)


## Sur la plateforme, la carte des chemins est celle du sol, 300 m plus bas.
class SansChemin extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _sicaire: Node
var _donnees: Node
var _perso: Personnage
var _talents: RefCounted
var _poses: Array = []
var _sans_chemin := SansChemin.new()
var _journal := FauxJournal.new()
var _infliges := 0
var _dossier := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("=== La branche du Sicaire ===")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			_dossier = argument.trim_prefix("--images=")
			DirAccess.make_dir_recursive_absolute(_dossier)
	_donnees = root.get_node("Joueur")
	_perso = _donnees.personnage
	_talents = _donnees.talents
	root.add_child(_journal)
	_donnees.coup_donne.connect(func(_c: Node3D, sort: String, voulu: int, _p: int, _e: String, critique: bool) -> void:
		if sort in SORTS:
			_infliges += voulu / 2 if critique else voulu)
	if _dossier != "":
		RenderingServer.render_loop_enabled = false  # rien à dessiner entre deux photos
		await _ouvrir("essai")
		_perso.gagner_niveaux(39)
		for id: String in ["piqure", "lame_fine", "lame_fine", "rouvrir_plaies", "plaies_profondes", "volte", "pas_vif"]:
			_talents.mettre(id)
		await _photographier()
		quit()
		return
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_perso.gagner_niveaux(29)
		_verifier(not _talents.mettre("piqure") and not _perso.sorts.connait("piqure")
			and _scene.get_node("Player/CombatJoueur").sorts_talents == null, "%s : la branche n'existe pas" % carte)
	await _ouvrir("essai")
	await _apprendre()
	await _piquer()
	await _rouvrir()
	await _volter()
	await _se_garder()
	_les_donnees()
	_relire()
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_poses.clear()
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	root.get_node("Debug")._modules["log"] = _journal
	_donnees.reinitialiser()
	_talents.relire_les_arbres({})
	await _images(5)
	if carte != "essai":
		return
	Catalogue.forcer_systeme("attaque_1_zone", false)  # on compte les coups d'un seul ennemi
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_sicaire = _combat.sorts_talents.sicaire
	_boite(SOL + Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0))


func _boite(ou: Vector3, taille: Vector3, nom := "Dalle") -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.name = nom
	corps.collision_layer = 1
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)
	return corps


## Un ennemi qui regarde le héros, qui n'avance ni ne frappe, sauf [param actif].
func _poser(ecart: Vector3, id := "squelette_guerrier", actif := false) -> Node3D:
	var e: Node3D = load("res://scripts/apparition.gd").creer(id)
	e.set_meta("poste_bulle", true)
	e.position = SOL + ecart + Vector3.UP * 0.02
	_scene.add_child(e)
	e._navigation = _sans_chemin
	e.pv_max = 1000000
	e.personnage.definir_pv_max(1000000)
	e.personnage.definir_pv(1000000)
	if not actif:
		e.vitesse = 0.001
		e.portee_attaque = 0.0
	e._regarder(SOL - e.position)
	_poses.append(e)
	return e


func _vider() -> void:
	for e in _poses:
		if is_instance_valid(e):
			e.free()
	_poses.clear()
	for touche in ["avancer", "reculer", "pas_gauche", "pas_droite"]:
		Input.action_release(touche)
	_combat.interrompre()
	_combat._recharges.clear()
	_perso.restaurer_tout()
	_joueur.global_position = SOL + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	_joueur.camera_rig.rotation.y = PI  # derrière lui
	_journal.lignes.clear()
	await _images(5)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


func _jouer(id: String) -> bool:
	var parti: bool = _combat.lancer(id)
	await _secondes(1.0)
	return parti


func _a_ecrit(debut: String) -> bool:
	return _journal.lignes.any(func(ligne: String) -> bool: return ligne.begins_with(debut))


func _attendu(id: String) -> int:
	var fiche: Dictionary = _donnees.capacite(id)
	return _perso.degats_portes(int(fiche["degats"]), _combat.bonus_degats, _perso.caracteristique_de(fiche))


# --- Apprendre ------------------------------------------------------------------

func _apprendre() -> void:
	print("-- Une branche comme les autres --")
	_perso.gagner_niveaux(39)
	var barre: Array = _perso.sorts.obtenir_barre()
	var mana := _perso.obtenir_mana_max()
	_verifier(SORTS.all(func(id: String) -> bool: return not _perso.sorts.connait(id)), "sans point : aucun de ses sorts")
	await _images(3)
	_verifier(_sicaire._signes != null and not _sicaire._signes.visible, "ni ses gouttes")
	for id: String in ["piqure", "lame_fine", "lame_fine", "rouvrir_plaies", "plaies_profondes", "plaies_profondes",
			"volte", "pas_vif", "pas_vif", "pas_vif", "detourner", "charge", "foudre"]:
		_verifier(_talents.mettre(id), "point mis : %s %s" % [id, _talents.refus(id)])
	_verifier(SORTS.all(func(id: String) -> bool: return _perso.sorts.connait(id)) and _perso.sorts.connait("charge_chevalier")
		and _perso.sorts.connait("foudre"), "ses quatre sorts, avec la charge et la foudre")
	_verifier(range(barre.size()).all(func(i: int) -> bool: return barre[i] == "" or barre[i] == _perso.sorts.obtenir_barre()[i]),
		"la barre d'avant ne bouge pas : %s" % [_perso.sorts.obtenir_barre()])
	_verifier(_perso.obtenir_mana_max() == mana, "la mana non plus : %d" % mana)
	_verifier(_donnees.capacite("piqure")["degats"] == roundi(Catalogue.obtenir_capacite("piqure")["degats"] * 1.2),
		"Lame fine, 2 points : +20 %")
	await _images(3)
	_verifier(_sicaire._signes.visible, "Piqûre apprise : les gouttes sous la vie de la cible")


# --- Les plaies -------------------------------------------------------------------

func _piquer() -> void:
	print("-- Piqûre --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	await _images(3)
	_infliges = 0
	var mana := _perso.obtenir_mana()
	var cout: int = _perso.presser(_donnees.capacite("piqure"))["cout_mana"]
	_verifier(_combat.lancer("piqure") and _perso.obtenir_mana() == mana - cout, "%d de mana" % cout)
	await _secondes(1.0)
	_verifier(_sicaire.plaies_de(e) == 1 and _infliges == _attendu("piqure"), "de face : 1 plaie, %d dégâts" % _infliges)
	e.set_physics_process(false)  # sinon il se retourne au premier coup
	e._regarder(Vector3(0.0, 0.0, 1.0))
	_verifier(_sicaire.dans_le_dos(e) and await _jouer("piqure") and _sicaire.plaies_de(e) == 3, "dans le dos : 2 de plus (%d)" % _sicaire.plaies_de(e))
	for i in 3:
		await _jouer("piqure")
	_verifier(_sicaire.plaies_de(e) == 5, "jamais plus de cinq (%d)" % _sicaire.plaies_de(e))
	_verifier(_a_ecrit("piqûre sur squelette"), "au journal : %s" % _journal.lignes[0])
	await _jouer("coup_puissant")
	_verifier(_sicaire.plaies_de(e) == 5, "un autre coup n'y touche pas")
	await _secondes(7.2)
	_verifier(_sicaire.plaies_de(e) == 0, "refermées 8 s après la dernière")
	_perso.equipement.equiper_objet("arme", "arc")
	_verifier(not _combat.lancer("piqure") and _combat.sorts_talents.refus(Catalogue.obtenir_capacite("piqure")) == FrappesTalents.REFUS["contact"],
		"avec un arc : « %s »" % FrappesTalents.REFUS["contact"])
	_perso.equipement.equiper_objet("arme", "epee")


func _rouvrir() -> void:
	print("-- Rouvrir les plaies --")
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	await _images(3)
	var mana := _perso.obtenir_mana()
	_verifier(not _combat.lancer("rouvrir_plaies") and _perso.obtenir_mana() == mana, "sans plaie : refusé, rien n'est dépensé")
	var de_dos := float(Catalogue.obtenir_capacite("rouvrir_plaies")["facteur_de_dos"])
	for cas: Array in [["squelette_guerrier", 1, false, 0.2], ["squelette_guerrier", 5, true, de_dos], ["gardien_ogre", 5, false, 1.0]]:
		await _vider()
		e = _poser(Vector3(0.0, 0.0, 1.8), cas[0])
		e.set_physics_process(false)
		if cas[2]:
			e._regarder(Vector3(0.0, 0.0, 1.0))
		await _images(3)
		_sicaire._plaies[e.get_instance_id()] = [e, cas[1], 8.0]
		_infliges = 0
		_combat.lancer("rouvrir_plaies")
		await _secondes(0.5)
		var effets := _scene.find_children("PlaiesRouvertes*", "Node3D", true, false)
		_verifier(effets.size() == 1 and effets[0].find_children("*", "MeshInstance3D", true, false).size() == cas[1]
			and effets[0].find_children("*", "CPUParticles3D", true, false).size() == (1 if cas[0] == "gardien_ogre" else 0),
			"%s : %d entaille(s), %s" % [cas[0], cas[1], "du sang" if cas[0] == "gardien_ogre" else "pas de sang"])
		await _secondes(1.4)
		_verifier(absi(_infliges - roundi(_attendu("rouvrir_plaies") * cas[3])) <= 1 and _sicaire.plaies_de(e) == 0,
			"%d plaie(s)%s : %d dégâts" % [cas[1], " dans le dos" if cas[2] else "", _infliges])
	_verifier(_a_ecrit("5 plaies rouvertes sur"), "au journal : %s" % [_journal.lignes])


# --- La volte -----------------------------------------------------------------------

func _volter() -> void:
	print("-- Volte --")
	for depart: Vector3 in [Vector3(0.0, 0.0, 5.0), Vector3(3.0, 0.0, 12.0), Vector3(-1.0, 0.0, 1.5)]:
		await _vider()
		var e := _poser(depart, "squelette_guerrier", true)
		await _images(3)
		_joueur.get_node("Ciblage").choisir(e)
		_verifier(_combat.lancer("volte"), "volte à %.1f m" % depart.length())
		await _secondes(0.6)
		var vers: Vector3 = _sicaire._vers(e)
		_verifier(_sicaire.regard(e).dot(vers) > 0.8 and _joueur.global_position.distance_to(e.global_position) < 2.8, "le voilà derrière lui")
		var devant := Vector3(sin(_joueur.cap), 0.0, cos(_joueur.cap))
		var vue := -(_joueur.camera_rig as Node3D).global_basis.z
		_verifier(devant.dot(vers) > 0.95 and Vector3(vue.x, 0.0, vue.z).normalized().dot(vers) > 0.95,
			"et tourné vers lui, la caméra aussi (%.2f, %.2f)" % [devant.dot(vers), Vector3(vue.x, 0.0, vue.z).normalized().dot(vers)])
	_verifier(_a_ecrit("volte dans le dos de squelette"), "écrite au journal")

	await _vider()
	var cible := _poser(Vector3(0.0, 0.0, 5.0))
	var murs: Array = []
	for cote: float in [-1.0, 1.0]:
		murs.append(_boite(SOL + Vector3(2.0 * cote, 1.5, 6.0), Vector3(1.6, 3.0, 5.0), "MurDEssai"))
	await _images(3)
	_combat.lancer("volte")
	await _secondes(0.7)
	_verifier(_a_ecrit("volte : esquive") and "MurDEssai" in _journal.lignes[0] and is_instance_valid(cible),
		"des murs des deux côtés : une esquive, et le journal dit pourquoi : %s" % [_journal.lignes])
	for mur: Node in murs:
		mur.free()

	await _vider()
	_poser(Vector3(0.0, 0.0, 4.0))
	Input.action_press("pas_droite")
	await _images(3)
	var avant := _joueur.global_position
	_combat.lancer("volte")
	await _images(18)
	Input.action_release("pas_droite")
	var fait := _joueur.global_position - avant
	_verifier(absf(fait.x) > 5.0 and absf(fait.x) < 7.5, "en courant de côté : esquive de %.1f m" % absf(fait.x))

	await _vider()
	var gestes: Node = load("res://scripts/boss_final/terre/gestes.gd").new()
	_scene.add_child(gestes)
	gestes.suivre([_joueur])
	_combat.lancer("volte")
	await _images(3)
	_verifier(gestes.esquive(_joueur), "dans un combat final, elle compte comme un dash")
	gestes.free()


# --- La garde -------------------------------------------------------------------------

func _se_garder() -> void:
	print("-- Détourner --")
	await _vider()
	_perso.definir_mana(200)
	_combat._recharges["volte"] = 1.8
	var vie := _perso.obtenir_pv()
	_verifier(_combat.lancer("detourner") and _combat.bouclier_leve(), "la garde se lève")
	_combat.recevoir_degats(500)
	_combat.recevoir_degats(500)
	var rendue := ceili(_perso.obtenir_mana_max() * 0.04)
	_verifier(_perso.obtenir_pv() == vie and absi(_perso.obtenir_mana() - (200 - int(_donnees.capacite("detourner")["cout_mana"]) + rendue)) <= 2,
		"deux coups parés, payés une fois : 4 %% de la barre, %d, il en a %d" % [rendue, _perso.obtenir_mana()])
	_verifier(_combat.recharge_restante("volte") == 0.0, "la volte est prête")
	var e := _poser(Vector3(0.0, 0.0, 1.8))
	_verifier(_sicaire.dans_le_dos(e), "ses coups comptent comme dans le dos, même de face")
	_verifier(_a_ecrit("garde levée") and _a_ecrit("coup détourné : +%d de mana" % rendue), "au journal : %s" % [_journal.lignes])
	await _vider()
	await _secondes(2.2)
	_journal.lignes.clear()
	_perso.definir_mana(200)
	_combat.lancer("blocage")
	_combat.recevoir_degats(500)
	_verifier(_perso.obtenir_mana() <= 200 and _journal.lignes.is_empty(), "le bouclier ordinaire, lui, ne rend rien (%d)" % _perso.obtenir_mana())


func _les_donnees() -> void:
	print("-- Les données --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "sans faute : %s" % [Catalogue.lister_erreurs()])
	for id: String in ["piqure", "rouvrir_plaies"]:
		var fiche := Catalogue.obtenir_capacite(id)
		_verifier(RegleDegats.dans_la_regle(fiche), "%s : base %d, la règle dit %.1f" % [id, fiche["degats"], RegleDegats.attendu(fiche)])


func _relire() -> void:
	print("-- La partie relue --")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var ancien: String = sauvegarde.chemin
	sauvegarde.chemin = CHEMIN
	_perso.sorts.deplacer_dans_barre(0, "volte")
	sauvegarde.sauvegarder(Vector3.ZERO, _donnees)
	var relu := Joueur.new()
	_verifier(sauvegarde.charger(relu)["reussite"] and relu.talents.vers_dictionnaire()["rangs"] == _talents.vers_dictionnaire()["rangs"]
		and relu.personnage.sorts.obtenir_barre() == _perso.sorts.obtenir_barre(), "points et barre : %s" % [_perso.sorts.obtenir_barre()])
	relu.free()
	sauvegarde.chemin = ancien
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)


# --- Les photos -------------------------------------------------------------------------

# Au sol, en terrain dégagé : la caméra du jeu après une volte, puis les plaies de trois quarts.
func _photographier() -> void:
	for ecran in get_nodes_in_group("prechauffage"):  # il rallume le dessin et couvre l'écran
		ecran.free()
	RenderingServer.render_loop_enabled = false
	var champ := Vector3(-30.0, 0.0, 0.0)
	for cas: Array in [["squelette_guerrier", "1_apres_la_volte", "2_plaies_os"], ["gardien_ogre", "", "3_plaies_sang"]]:
		await _vider()
		_joueur.global_position = champ
		await _secondes(1.0)
		var e := _poser(champ - SOL + Vector3(0.0, 0.5, 6.0), cas[0])
		e._regarder(Vector3(0.0, 0.0, -1.0))
		await _secondes(1.0)
		_joueur.get_node("Ciblage").choisir(e)
		_combat.lancer("volte")
		await _secondes(0.8)
		if cas[1] != "":
			await _photo(cas[1])
		var cam := Camera3D.new()
		cam.fov = 50.0
		_scene.add_child(cam)
		var ecart: Vector3 = (_joueur.global_position - e.global_position) * Vector3(1.0, 0.0, 1.0)
		var milieu := (_joueur.global_position + e.global_position) / 2.0
		cam.look_at_from_position(milieu + ecart.normalized().cross(Vector3.UP) * 2.7 + ecart.normalized() * 1.5 + Vector3.UP * 1.7, milieu + Vector3.UP)
		cam.make_current()
		_sicaire._plaies[e.get_instance_id()] = [e, 5, 8.0]
		_combat.lancer("rouvrir_plaies")
		for i in 60:
			if not _scene.find_children("PlaiesRouvertes*", "Node3D", false, false).is_empty():
				break
			await _images(1)
		await _secondes(0.27)
		await _photo(cas[2])
		_joueur.camera_rig.get_node("PitchPivot/SpringArm3D/Camera3D").make_current()
		cam.free()


func _photo(nom: String) -> void:
	paused = true
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_dossier, nom])
	print("PHOTO %s" % nom)
	RenderingServer.render_loop_enabled = false
	paused = false
