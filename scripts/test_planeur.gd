extends SceneTree
## =============================================================================
## test_planeur.gd — Le héros tient son planeur (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_planeur.gd
## À plat ventre, les deux mains sur la barre, l'arme dans le dos ; en vol de
## combat et pendant une attaque, l'aile au dos et l'arme en main. Les règles du
## vol sont dans test_vol_plane.gd, test_vol_combat.gd et test_pique.gd.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
## Une main serre la barre si le creux de sa paume en est à moins de tant (m).
const PRISE := 0.09
## La toile commence à cette hauteur au-dessus de la barre (fabriquer_planeur.py, QUEUE).
const TOILE := 1.10

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _chevalier: Node3D
var _vol: Node
var _donnees: Node
var _pilote: Skeleton3D
var _corps: Skeleton3D
var _journal: Node
## La cape du héros réaliste, au pire depuis _surveiller_la_cape() : de combien elle passe
## devant le buste, et sa hauteur au-dessus de la barre (m).
var _cape_devant := -INF
var _cape_haute := -INF


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	_ouvrir_un_journal()
	await _ouvrir("essai")
	_tester_le_modele()
	await _tester_le_vol_plane()
	await _tester_le_virage()
	await _tester_le_pique()
	await _tester_l_atterrissage()
	await _tester_le_combat()
	await _tester_les_autres_armes()
	await _tester_la_mort()
	Catalogue.forcer_systeme("heros_rodeur", false)
	await _ouvrir("essai")
	await _tester_le_chevalier()
	print("\n-- La carte de jeu --")
	await _ouvrir("jeu")
	await _tester_le_vol_d_avant()
	print("\n-- Une carte qui hérite de la carte d'essai --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_verifier(Catalogue.systeme_actif("pique") and not Catalogue.systeme_actif("planeur"), "elle a le piqué, pas le planeur")
	await _tester_le_vol_d_avant()
	CarteHeritiere.ranger()
	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


# Le vrai module du journal, comme dans test_fichier_de_partie.gd.
func _ouvrir_un_journal() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal


func _nb_de_lignes(texte: String) -> int:
	return FileAccess.get_file_as_string(_journal._chemin_fichier).count(texte)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame
	await process_frame


func _jusqu_a(condition: Callable, secondes: float) -> bool:
	for i in int(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene != _scene:
			break
	await _images(10)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_chevalier = _joueur.get_node("Knight")
	_vol = _joueur.get_node("VolPlane")
	_joueur.get_node("StatsVitales").invincible = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_pilote = _chevalier.find_children("*", "Skeleton3D", true, false)[0]
	_corps = _pilote.get_node_or_null("CopieDesPoses/Corps")


func _equiper() -> void:
	for piece in [["arme", "epee"], ["bouclier", "ecu"]]:
		if not _donnees.inventaire.possede(piece[1]):
			_donnees.inventaire.ajouter(piece[1])
		_donnees.equiper(piece[0], piece[1])


## En vol plané, haut dans le ciel, depuis une seconde.
func _planer() -> void:
	_vol.arreter()
	_vol.decoller()
	var ou: Vector3 = _scene.get_node("SpawnPoint").global_position + Vector3.UP * 90.0
	_joueur.global_position = ou
	_vol._derniere_position = ou
	_joueur.velocity = Vector3.ZERO  # l'élan du saut est fini
	_vol._planer()
	await _images(60)


func _os(nom: String) -> Vector3:
	return _pilote.global_transform * HerosVisible.pose(_pilote, nom).origin


func _pied() -> Vector3:
	return _corps.global_transform * _corps.get_bone_global_pose(_corps.find_bone("foot.l")).origin


# De la main à l'axe de la barre.
func _ecart(cote: String) -> float:
	var dans_l_aile: Vector3 = _vol._planeur.global_transform.affine_inverse() * _os("handslot." + cote)
	return Vector2(dans_l_aile.y, dans_l_aile.z).length()


func _attache(emplacement: String) -> BoneAttachment3D:
	return _pilote.get_node_or_null("Equipement_" + emplacement)


func _au_dos() -> bool:
	return _attache("arme").bone_name == "chest" and _attache("bouclier").bone_name == "chest"


func _en_main() -> bool:
	return _attache("arme").bone_name == "handslot.r" and _attache("bouclier").bone_name == "handslot.l"


func _milieu(noeud: Node3D) -> Vector3:
	var mailles := noeud.find_children("*", "MeshInstance3D", true, false)
	return mailles[0].global_transform * mailles[0].get_aabb().get_center()


# De combien le dessous de [param noeud] est plus haut que le buste : son épaisseur ne compte pas.
func _dessous(noeud: Node3D) -> float:
	var bas := INF
	for maille: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		for point in maille.mesh.get_faces():
			bas = minf(bas, (maille.global_transform * point).y)
	return bas - _os("chest").y


func _degres() -> float:
	return rad_to_deg(_chevalier.rotation.x)


func _surveiller_la_cape() -> void:
	_cape_devant = -INF
	_cape_haute = -INF
	if not _corps.skeleton_updated.is_connected(_regarder_la_cape):
		_corps.skeleton_updated.connect(_regarder_la_cape)


# Lue pendant l'image : Godot remet ensuite les os à la place d'avant les ressorts.
func _regarder_la_cape() -> void:
	var rang := _corps.find_bone("chest")
	var buste := _corps.get_bone_global_pose(rang)
	var face := (buste.basis * _corps.get_bone_global_rest(rang).basis.inverse() * Vector3.BACK).normalized()
	var bassin := _corps.get_bone_global_pose(_corps.find_bone("hips")).origin
	for bande in range(1, 6):
		for i in range(2, 7):
			var os := _corps.get_bone_global_pose(_corps.find_bone("cape_%d_%d" % [bande, i])).origin
			if bande == 3:
				_cape_devant = maxf(_cape_devant, (os - Geometry3D.get_closest_point_to_segment(os, bassin, buste.origin)).dot(face))
			if _vol._planeur.tenu():
				_cape_haute = maxf(_cape_haute, (_vol._planeur.global_transform.affine_inverse() * _corps.global_transform * os).y)


func _verifier_la_cape(quand: String) -> void:
	_verifier(_cape_devant > -INF and _cape_devant < 0.1, "%s : la cape ne traverse pas le corps (%.2f m)" % [quand, _cape_devant])
	_verifier(_cape_haute < TOILE - 0.05, "%s : la cape reste sous la toile (%.2f m au-dessus de la barre, toile à %.2f)" % [quand, _cape_haute, TOILE])


func _tester_le_modele() -> void:
	print("\n-- Le modèle --")
	_verifier(Catalogue.systeme_actif("planeur") and _vol._planeur != null, "le planeur est sur la carte d'essai")
	var triangles := 0
	var noms := []
	for m: MeshInstance3D in _vol._planeur.find_children("*", "MeshInstance3D", true, false):
		noms.append(str(m.name))
		for s in m.mesh.get_surface_count():
			triangles += m.mesh.surface_get_array_index_len(s) / 3
			_verifier(m.mesh.surface_get_material(s).vertex_color_use_as_albedo, "%s, matière %d : ses nuances sont lues" % [m.name, s])
	noms.sort()
	_verifier(noms == ["Aile", "Armature", "Barre"] and triangles < 3000, "trois morceaux, %d triangles %s" % [triangles, noms])
	_verifier(not _vol._voile.visible, "rangé tant qu'on est au sol")
	_verifier(not _chevalier.find_children("*", "Skeleton3D", true, false).is_empty()
		and _chevalier.find_children("*", "Skeleton3D", true, false)[0] == _pilote, "le squelette du héros reste le premier trouvé")


func _tester_le_vol_plane() -> void:
	print("\n-- Le vol plané --")
	_equiper()
	await _images(5)
	_verifier(_en_main(), "au sol : épée et bouclier en main")
	await _planer()
	_verifier(absf(_degres() - 80.0) < 3.0, "couché à %.0f°" % _degres())
	var tete := _os("head")
	_verifier(absf(tete.y - _pied().y) < 0.45, "à plat ventre : tête et pieds à la même hauteur (%.2f m)" % (tete.y - _pied().y))
	_verifier(absf((_os("head").y + _pied().y) * 0.5 - _joueur.global_position.y - 1.0) < 0.4, "il tourne autour de son milieu, pas de ses pieds")
	_verifier(_ecart("l") < PRISE and _ecart("r") < PRISE, "les deux mains sur la barre (%.3f et %.3f m)" % [_ecart("l"), _ecart("r")])
	_verifier(_os("handslot.l").distance_to(_os("handslot.r")) > 0.3, "mains écartées")
	_verifier(_corps.get_bone_pose_rotation(_corps.find_bone("middle_02_l")).angle_to(
		_corps.get_bone_rest(_corps.find_bone("middle_02_l")).basis.get_rotation_quaternion()) > 0.9, "doigts serrés")
	var aile := _vol._planeur.find_child("Aile", true, false) as MeshInstance3D
	_verifier(_milieu(_vol._planeur).y > tete.y + 0.4, "l'aile est au-dessus de lui (%.2f m)" % (_milieu(_vol._planeur).y - tete.y))
	_verifier(aile.global_basis.y.normalized().y > 0.98, "l'aile est à plat")
	_verifier(_vol._planeur._barre.visible and not _vol._planeur._armature.visible, "la barre se voit, pas l'armature du dos")
	_verifier(_joueur.get_node("AnimationPlayer").current_animation == Planeur.CLIP, "la pose du planeur est jouée")
	_verifier(_au_dos() and _attache("arme").is_visible_in_tree(), "épée et bouclier dans le dos")
	# Le ventre est vers le bas : ce qui est au dos est plus haut que le buste.
	var au_dessus := _dessous(_attache("arme"))
	_verifier(au_dessus > 0.1 and au_dessus < 0.32, "l'épée est posée sur le dos (dessous à %.2f m du buste)" % au_dessus)
	_verifier(_milieu(_attache("arme")).y < _milieu(_vol._planeur).y - 0.2, "l'épée ne touche pas l'aile")
	_verifier(_nb_de_lignes("[planeur] ouvert : deux mains sur la barre, armes dans le dos") == 1, "journal : planeur ouvert, une seule ligne")
	var barre: Vector3 = _vol._planeur.position
	_surveiller_la_cape()
	var bouge := 0.0
	for i in 60:
		await physics_frame
		bouge = maxf(bouge, _vol._planeur.position.distance_to(barre))
	_verifier(bouge < 0.05, "l'aile ne tremble pas (%.3f m en une seconde)" % bouge)
	_verifier_la_cape("en vol")


func _tester_le_virage() -> void:
	print("\n-- Le virage --")
	_surveiller_la_cape()
	Input.action_press("pas_droite")
	await _images(20)
	var aile: float = _vol._planeur.global_basis.x.normalized().y
	var corps := _chevalier.global_basis.x.normalized().y
	_verifier(absf(aile) > 0.2 and absf(aile - corps) < 0.02, "l'aile et le corps se penchent ensemble (%.2f, %.2f)" % [aile, corps])
	_verifier(_ecart("l") < PRISE and _ecart("r") < PRISE, "les mains restent sur la barre")
	Input.action_release("pas_droite")
	await _images(30)
	_verifier_la_cape("en virage")


func _tester_le_pique() -> void:
	print("\n-- Le piqué --")
	await _planer()
	_surveiller_la_cape()
	var regard: Node3D = _joueur.camera_rig.pitch_pivot
	regard.rotation.x = deg_to_rad(-55.0)
	Input.action_press("avancer")
	await _images(80)
	_verifier(_degres() > 115.0 and _degres() < 135.0, "plein piqué : %.0f°" % _degres())
	_verifier(_os("head").y < _pied().y - 0.6, "la tête la première")
	_verifier(_ecart("l") < PRISE and _ecart("r") < PRISE, "les mains restent sur la barre")
	_verifier(_au_dos(), "l'épée reste dans le dos")
	_verifier_la_cape("en piqué")
	_surveiller_la_cape()
	regard.rotation.x = deg_to_rad(18.0)
	await _images(65)
	_verifier(_joueur.velocity.y > 3.0 and _degres() < 75.0, "il remonte, le nez levé (%.0f°, %.1f m/s)" % [_degres(), _joueur.velocity.y])
	_verifier(_ecart("l") < PRISE and _ecart("r") < PRISE, "les mains restent sur la barre")
	_verifier_la_cape("en remontée")
	Input.action_release("avancer")
	regard.rotation.x = 0.0


func _tester_l_atterrissage() -> void:
	print("\n-- L'atterrissage --")
	_vol.arreter()
	_vol.decoller()
	var ou: Vector3 = _scene.get_node("SpawnPoint").global_position + Vector3.UP * 11.0
	_joueur.global_position = ou
	_vol._derniere_position = ou
	_verifier(_tourner_vers_un_couloir_libre(ou), "un couloir sans arbre pour se poser")
	_joueur.velocity = Vector3.ZERO  # l'élan du saut est fini
	_vol._planer()
	await _images(60)
	_verifier(absf(_degres() - 80.0) < 6.0, "à 7 m du sol, encore à plat (%.0f°)" % _degres())
	var replies := _nb_de_lignes("[planeur] replié : arme en main")
	var dernier := 90.0
	_surveiller_la_cape()
	while _vol.actif():
		dernier = _degres()
		await physics_frame
	_verifier(_joueur.is_on_floor(), "il s'est posé sur le sol")
	_verifier(dernier < 45.0, "les pieds vers le sol au moment de le toucher (%.0f°)" % dernier)
	await _images(20)
	_verifier_la_cape("à l'atterrissage")
	# Au sol, impact_joueur.gd le penche de côté tant qu'il finit de tourner.
	for i in 120:
		if absf(_chevalier.rotation.z) < deg_to_rad(0.1):
			break
		await _images(1)
	var de_cote := rad_to_deg(_chevalier.rotation.z)
	_verifier(_chevalier.position == Vector3.ZERO and is_zero_approx(_degres()) and absf(de_cote) < 0.1,
		"debout, à sa place (%s, %.2f°, %.2f° de côté)" % [_chevalier.position, _degres(), de_cote])
	_verifier(not _vol._voile.visible and _en_main(), "planeur replié, épée et bouclier en main")
	_verifier(_nb_de_lignes("[planeur] replié : arme en main") == replies + 1, "journal : planeur replié")


# En planant de [param ou], 11 m de haut, on touche le sol 55 m plus loin.
func _tourner_vers_un_couloir_libre(ou: Vector3) -> bool:
	var espace := _joueur.get_world_3d().direct_space_state
	for pas in 24:
		_joueur.camera_rig.tourner(deg_to_rad(15.0), 0.0, true)
		var devant: Vector3 = _joueur.devant()
		var libre := true
		for ecart in [-1.0, 0.0, 1.0]:
			var de: Vector3 = ou + devant.cross(Vector3.UP) * ecart + Vector3.UP
			var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				de, de + devant * 55.0 + Vector3.DOWN * 11.0, _joueur.collision_mask, [_joueur.get_rid()]))
			libre = libre and (touche.is_empty() or touche["normal"].y > 0.7)
		if libre:
			return true
	return false


func _tester_le_combat() -> void:
	print("\n-- Le vol de combat --")
	_vol.decoller({"duree_combat": 1.5}, true)
	await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.COMBAT, 5.0)
	await _images(40)
	_verifier(_en_main(), "en combat : épée et bouclier en main")
	_verifier(_vol._planeur._armature.visible and not _vol._planeur._barre.visible, "l'aile est fixée au dos")
	var tete := _os("head")
	_verifier(_milieu(_vol._planeur).y > tete.y + 0.35, "l'aile est au-dessus de sa tête (%.2f m)" % (_milieu(_vol._planeur).y - tete.y))
	_verifier(_nb_de_lignes("[planeur] ouvert : fixé au dos, arme en main") == 1, "journal : planeur fixé au dos")
	await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.RETOUR, 5.0)
	_joueur.global_position.y += 1.0
	await _images(40)
	_verifier(_au_dos() and _ecart("l") < PRISE and _ecart("r") < PRISE, "descente : les mains reprennent la barre (%.3f m)" % _ecart("l"))
	var combat: Node = _joueur.get_node("CombatJoueur")
	_verifier(combat.lancer("coup_rapide"), "il attaque pendant la descente")
	await _images(6)
	_verifier(_en_main() and not _vol._planeur.tenu(), "il lâche la barre pour frapper")
	_verifier(await _jusqu_a(func() -> bool: return _vol._planeur.tenu() or not _vol.actif(), 4.0) and _vol.actif(),
		"puis il la reprend")
	_verifier(_joueur.get_node("AnimationPlayer").current_animation == Planeur.CLIP, "avec sa pose de vol")
	await _jusqu_a(func() -> bool: return not _vol.actif(), 20.0)
	await _images(10)
	_verifier(_en_main() and _chevalier.position == Vector3.ZERO, "au sol : arme en main")


# Arc et arbalète : le bouclier reste dans le dos même quand ils sont en main.
func _tester_les_autres_armes() -> void:
	print("\n-- Les autres armes --")
	var combat: Node = _joueur.get_node("CombatJoueur")
	combat.sans_recharge = true
	for arme: String in ["hache", "arc", "arbalete"]:
		if not _donnees.inventaire.possede(arme):
			_donnees.inventaire.ajouter(arme)
		_donnees.equiper("arme", arme)
		await _images(20)
		var main := _attache("arme").bone_name
		var bras := _attache("bouclier").bone_name
		_verifier(main.begins_with("handslot") and bras == ("handslot.l" if arme == "hache" else "chest"), "%s : en main au sol" % arme)
		await _planer()
		_verifier(_au_dos() and _ecart("l") < PRISE and _ecart("r") < PRISE, "%s : dans le dos, les deux mains sur la barre" % arme)
		var au_dessus := _dessous(_attache("arme"))
		_verifier(au_dessus > 0.1 and au_dessus < 0.32, "%s : posée sur le dos (dessous à %.2f m du buste)" % [arme, au_dessus])
		_verifier(combat.lancer("blocage"), "%s : il peut parer en planant" % arme)
		await _images(2)
		_verifier(not _vol._planeur.tenu() and _attache("bouclier").bone_name == "handslot.l"
			and _attache("arme").bone_name == ("handslot.r" if arme == "hache" else "chest"), "%s : il lâche la barre, le bouclier au bras" % arme)
		_verifier(await _jusqu_a(func() -> bool: return not combat.bouclier_leve(), 6.0), "%s : la garde finit" % arme)
		await _images(40)
		_verifier(_vol.actif() and _au_dos() and _ecart("l") < PRISE and _ecart("r") < PRISE
			and _joueur.get_node("AnimationPlayer").current_animation == Planeur.CLIP, "%s : puis il la reprend" % arme)
		_vol.arreter()
		await _jusqu_a(func() -> bool: return _joueur.is_on_floor(), 20.0)
		await _images(10)
		_vol.decoller({"duree_combat": 1.5}, true)
		await _jusqu_a(func() -> bool: return _vol.etat == _vol.Etat.COMBAT, 5.0)
		await _images(20)
		_verifier(_attache("arme").bone_name == main and _attache("bouclier").bone_name == bras,
			"%s : en main pour le vol de combat du tremplin" % arme)
		_vol.arreter()
		await _jusqu_a(func() -> bool: return _joueur.is_on_floor(), 20.0)
		await _images(10)
		_verifier(_attache("arme").bone_name == main and _attache("bouclier").bone_name == bras, "%s : en main une fois posé" % arme)
	combat.sans_recharge = false
	_equiper()
	await _images(10)


func _tester_la_mort() -> void:
	print("\n-- La mort en vol --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _planer()
	_joueur.get_node("StatsVitales").invincible = false
	_joueur.get_node("StatsVitales").blesser(100000)
	await _images(3)
	_verifier(not _vol.actif() and not _vol._voile.visible, "la mort replie le planeur")
	_verifier(_chevalier.position == Vector3.ZERO and _en_main(), "le corps et les armes reviennent en place")
	await _images(60)
	var retour: Node = _joueur.get_node("RetourAuSpawn")
	_verifier(await _jusqu_a(func() -> bool: return not retour.en_cours(), 15.0), "il revient au départ")


func _tester_le_chevalier() -> void:
	print("\n-- Avec le chevalier (F1) --")
	_verifier(_corps == null, "le chevalier est de retour")
	_equiper()
	await _planer()
	_verifier(_ecart("l") < 0.2 and _ecart("r") < 0.2 and _au_dos(), "lui aussi tient la barre (%.2f et %.2f m)" % [_ecart("l"), _ecart("r")])
	_verifier(_milieu(_vol._planeur).y > _os("head").y + 0.4, "l'aile est au-dessus de lui")
	_vol.arreter()


# Système éteint : la voile, la pose et l'arme en main, comme avant.
func _tester_le_vol_d_avant() -> void:
	_verifier(_vol._planeur == null and _chevalier.get_node_or_null("Planeur") == null, "pas de planeur")
	_verifier(_chevalier.rotation_order == EULER_ORDER_YXZ, "son chevalier tourne comme avant")
	_equiper()
	await _planer()
	_verifier(_vol._voile is MeshInstance3D and _vol._voile.visible and absf(_degres() - 55.0) < 3.0, "la voile rouge et la pose d'avant (%.0f°)" % _degres())
	_verifier(_en_main() and _chevalier.position == Vector3.ZERO, "l'épée reste en main")
	_verifier(_vol._vent.mesh is BoxMesh and _vol._vent.amount == 24, "les traits de vent d'avant")
	_vol.arreter()
