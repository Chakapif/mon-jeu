extends SceneTree
## =============================================================================
## test_souffle_gueule.gd — Le feu de Cethiel part d'entre ses mâchoires
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_souffle_gueule.gd
## Avec chaque corps présent, à chaque image du souffle : le départ des flammes, la direction,
## et ce que le feu touche. Le milieu de la gueule se calcule sur les os des mâchoires.

const Cartes := preload("res://scripts/cartes.gd")
const ECART_M := 0.3
const CORPS := {"ancien": "res://scenes/boss_dragon.tscn", "resculpté": "res://scenes/boss_dragon_resculpte.tscn"}

var _echecs := 0
var _boss: Node3D
var _os: Skeleton3D
var _bouts := {}   # os de mâchoire -> son bout, dans le repère de l'os


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("duel_dragons", false)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var carte: Node3D = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	# Sans l'évènement de la manche 10, qui garde Cethiel endormie en coulisses.
	for nom in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := carte.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(carte)
	current_scene = carte
	await _images(20)
	_boss = get_first_node_in_group("boss")
	for nom: String in CORPS:
		if not ResourceLoader.exists(CORPS[nom]):
			print("\n-- Corps %s : pas dans cette version --" % nom)
			continue
		print("\n-- Corps %s --" % nom)
		await _habiller(CORPS[nom])
		await _un_souffle(nom)
	print("\nÉCHECS : %d" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _habiller(chemin: String) -> void:
	for enfant in _boss.modele_racine.get_children():
		enfant.free()
	_boss.lecteur = null
	var gardes: Dictionary = _boss.donnees["boss"].duplicate(true)
	_boss.donnees["boss"]["modele_resculpte"] = ""
	_boss.chemin_modele = chemin
	_boss._installer_modele()
	_boss.donnees["boss"] = gardes
	_boss.reglages = gardes
	_verifier(_boss.modele_racine.get_child(0).scene_file_path == chemin, chemin.get_file())
	_os = _boss.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	await _images(2)
	_trouver_les_bouts()


func _un_souffle(nom: String) -> void:
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	heros.get_node("CombatJoueur").intouchable = true
	heros.global_position = _boss.global_position + _boss.avant() * 12.0 + Vector3.UP
	_boss.traquer()
	await _images(5)
	_boss._joueur = heros
	_boss._frapper_le_sol()  # suivi du souffle, quand il est seul
	_verifier(_boss.phase == _boss.Phase.RECUL, "elle prépare son souffle")
	var pire := 0.0
	var fond := INF
	var bord := -INF
	var angle := 0.0
	var images := 0
	var semees := Vector3.INF
	for i in 60 * 8:
		await physics_frame
		await process_frame
		if _boss.phase != _boss.Phase.SOUFFLE:
			if images > 0:
				break
			continue
		images += 1
		if semees == Vector3.INF:
			semees = _boss._gueule()
		var depart: Dictionary = _depart()
		for point: Vector3 in [depart["ou"], semees]:
			var place := _dans_la_gueule(point)
			pire = maxf(pire, place.x)
			fond = minf(fond, place.y)
			bord = maxf(bord, place.y)
		angle = maxf(angle, rad_to_deg(depart["sens"].angle_to(_axe())))
	_verifier(images > 20, "%s : %d images de souffle" % [nom, images])
	_verifier(images > 20 and pire < ECART_M, "%s : le feu part à %.2f m au plus du milieu, entre les mâchoires" % [nom, pire])
	_verifier(fond > 0.3 and bord < 1.1, "%s : ni derrière la tête ni devant : de %.0f à %.0f %% de la longueur des mâchoires" % [nom, fond * 100, bord * 100])
	print("       écart entre le feu et l'axe des mâchoires : %.0f degrés au plus" % angle)
	_boss._annuler_attaque()
	await _images(90)


# D'où part le feu en ce moment, et vers où : le rayon (effets_dragons) ou les flammes simples.
func _depart() -> Dictionary:
	var zone: Variant = _boss._zone
	if is_instance_valid(zone) and zone.get("_rayon") != null:
		var habit: ShaderMaterial = zone._rayon.material_override
		var bouche: Vector3 = habit.get_shader_parameter("bouche")
		return {"ou": zone.global_position + bouche, "sens": ((habit.get_shader_parameter("impact") as Vector3) - bouche).normalized()}
	for feu in _boss.find_children("Souffle*", "CPUParticles3D", false, false):
		if feu.emitting:
			return {"ou": feu.global_position, "sens": feu.direction}
	return {"ou": Vector3.INF, "sens": Vector3.DOWN}


func _machoire(nom: String) -> Transform3D:
	return _os.global_transform * _os.get_bone_global_pose(_os.find_bone(nom))


func _milieu() -> Vector3:
	return (_machoire("jaw_upper") * (_bouts["jaw_upper"] as Vector3) + _machoire("jaw_lower") * (_bouts["jaw_lower"] as Vector3)) / 2.0


# Où est ce point par rapport à la ligne du milieu, de la charnière au bout des mâchoires :
# x, l'écart à cette ligne en mètres ; y, sa place le long d'elle (0 : charnière, 1 : bout).
func _dans_la_gueule(point: Vector3) -> Vector2:
	var charniere := (_machoire("jaw_upper").origin + _machoire("jaw_lower").origin) / 2.0
	var ligne := _milieu() - charniere
	var part := (point - charniere).dot(ligne) / ligne.length_squared()
	return Vector2(point.distance_to(charniere + ligne * part), part)


func _axe() -> Vector3:
	return (_milieu() - (_machoire("jaw_upper").origin + _machoire("jaw_lower").origin) / 2.0).normalized()


# Le bout de chaque mâchoire, d'après la peau qu'elle porte seule.
func _trouver_les_bouts() -> void:
	for nom in ["jaw_upper", "jaw_lower"]:
		var os := _os.find_bone(nom)
		var points := PackedVector3Array()
		for maille: MeshInstance3D in _boss.modele_racine.find_children("*", "MeshInstance3D", true, false):
			if maille.skin == null:
				continue
			var lien := -1
			for b in maille.skin.get_bind_count():
				if maille.skin.get_bind_name(b) == StringName(nom) or maille.skin.get_bind_bone(b) == os:
					lien = b
			for s in maille.mesh.get_surface_count():
				var t: Array = maille.mesh.surface_get_arrays(s)
				var par := int(t[Mesh.ARRAY_BONES].size() / t[Mesh.ARRAY_VERTEX].size())
				for v in t[Mesh.ARRAY_VERTEX].size():
					for k in par:
						if t[Mesh.ARRAY_BONES][v * par + k] == lien and t[Mesh.ARRAY_WEIGHTS][v * par + k] > 0.9:
							points.append(maille.skin.get_bind_pose(lien) * t[Mesh.ARRAY_VERTEX][v])
		var repos := _os.global_transform * _os.get_bone_global_rest(os)
		var bout := -INF
		for p in points:
			bout = maxf(bout, (repos * p).dot(_boss.avant()))
		var somme := Vector3.ZERO
		var nombre := 0
		for p in points:
			if (repos * p).dot(_boss.avant()) > bout - 0.6:
				somme += p
				nombre += 1
		_bouts[nom] = somme / maxi(nombre, 1)
