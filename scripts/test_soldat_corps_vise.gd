extends SceneTree
## =============================================================================
## test_soldat_corps_vise.gd — Les balles du Soldat touchent le corps que l'on voit
## =============================================================================
##   godot --headless --path . -s res://scripts/test_soldat_corps_vise.gd
## Plusieurs ennemis, du plus petit au plus grand : tête, pieds, à côté. La peau posée comme à
## l'écran sert de vérité, triangle par triangle.

const Calques := preload("res://scripts/calques.gd")
const Cartes := preload("res://scripts/cartes.gd")
const ICI := Vector3(0.0, 60.0, 0.0)  # en l'air : aucun arbre entre la balle et lui
const LOIN := 9.0
const ENNEMIS := [["mannequin", "mannequin"], ["ennemi", "squelette_guerrier"], ["ennemi", "squelette_arbaletrier"],
	["ennemi", "squelette_mage_feu"], ["ennemi", "squelette_chevalier"], ["ennemi", "squelette_golem"], ["gobelin_voleur", ""],
	["infernal", ""], ["elephant_guerre", ""], ["mondes/garm", ""]]

var _echecs := 0
var _nb := 0
var _carte: Node
var _joueur: CharacterBody3D
var _soldat: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	_echecs += int(not condition)
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 1500:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready() and current_scene.has_node("Player"):
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	await _physique(20)
	_carte.get_node("FaconsDeJouer").prendre("soldat")
	_soldat = _carte.get_node("FaconsDeJouer/SoldatDuFutur")
	await _physique(5)
	_verifier(_soldat.en_main, "le fusil est en main")
	for qui: Array in ENNEMIS:
		await _essayer(qui[0], qui[1])
	await _tester_la_marque()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _poser(scene: String, id: String) -> Node3D:
	var ennemi: Node3D = load("res://scenes/%s.tscn" % scene).instantiate()
	if id != "":
		ennemi.id_pnj = id
	ennemi.position = ICI
	_carte.add_child(ennemi)
	ennemi.set_physics_process(false)
	await _physique(12)
	ennemi.global_position = ICI
	await _physique(3)
	return ennemi


func _balle(depart: Vector3, but: Vector3) -> Dictionary:
	return _soldat._suivre_la_balle(depart, (but - depart).normalized(), 50.0)


# Ce que faisait la capsule seule, pour comparer.
func _capsule(depart: Vector3, but: Vector3, ennemi: Node3D) -> bool:
	var coup := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(depart,
		depart + (but - depart).normalized() * 60.0, Calques.PERSONNAGES, [_joueur.get_rid()]))
	return not coup.is_empty() and _soldat._ennemi_de(coup["collider"]) == ennemi


func _essayer(scene: String, id: String) -> void:
	var ennemi := await _poser(scene, id)
	var nom: String = ennemi.id_pnj
	var vise: RefCounted = _soldat.corps_vise
	print("-- %s --" % nom)
	var debut := Time.get_ticks_usec()
	var connu: bool = vise.connait(ennemi)
	var lecture := (Time.get_ticks_usec() - debut) / 1000.0
	_verifier(connu, "son corps visible est connu : %d pièces, lues en %.1f ms" % [vise._pieces(ennemi).size(), lecture])
	if not connu:
		ennemi.free()
		return
	var bornes: Vector2 = vise.hauteurs(ennemi) - Vector2.ONE * ICI.y
	var haut: float = ennemi.collision.position.y + (ennemi.collision.shape.height / 2.0 if "height" in ennemi.collision.shape else 0.0)
	print("        il se voit de %.2f à %.2f m ; sa capsule monte à %.2f m" % [bornes.x, bornes.y, haut])
	var grand := bornes.y - bornes.x
	var depart := ICI + Vector3(0.0, bornes.x + grand * 0.6, LOIN + grand)
	var tete: Variant = vise.tete(ennemi)
	if tete == null:
		var hautes: Array = vise._pieces(ennemi).filter(func(p: Dictionary) -> bool: return p["triangles"] != null)
		tete = ICI + Vector3.UP * (bornes.y - grand * 0.08)
		print("        aucun os de tête, %d mailles sans squelette" % hautes.size())
	var coup := _balle(depart, tete)
	_verifier(coup["ennemi"] == ennemi and coup["tete"], "au milieu de la tête (%.2f m) : touché, à la tête ; la capsule seule : %s"
		% [tete.y - ICI.y, "touchée" if _capsule(depart, tete, ennemi) else "RIEN"])
	_verifier(_balle(depart, ICI + Vector3.UP * (bornes.y + 0.5))["ennemi"] == null, "un demi-mètre au-dessus : rien")
	_verifier(_balle(depart, ICI + Vector3(ennemi.global_position.x + grand * 2.5, bornes.y * 0.5, 0.0))["ennemi"] == null, "à côté : rien")
	_comparer(ennemi, bornes, depart)
	debut = Time.get_ticks_usec()
	for i in 100:
		_balle(depart, tete)
	print("        une balle coûte %.2f ms" % ((Time.get_ticks_usec() - debut) / 100000.0))
	ennemi.free()
	await _physique(2)


# La peau dans son geste du moment, chaque point porté par tous ses os : ce que dessine la carte
# graphique. Godot sait le faire (bake_mesh_from_current_skeleton_pose), mais pas sans écran.
func _peau_posee(maille: MeshInstance3D, squelette: Skeleton3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	var os: Array = []
	for lien in maille.skin.get_bind_count():
		var nom := maille.skin.get_bind_name(lien)
		var rang := squelette.find_bone(nom) if nom != &"" else maille.skin.get_bind_bone(lien)
		os.append(squelette.get_bone_global_pose(rang) * maille.skin.get_bind_pose(lien) if rang >= 0 else Transform3D())
	for surface in maille.mesh.get_surface_count():
		var listes: Array = maille.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = listes[Mesh.ARRAY_VERTEX]
		var liens: PackedInt32Array = listes[Mesh.ARRAY_BONES]
		var poids: PackedFloat32Array = listes[Mesh.ARRAY_WEIGHTS]
		var par_point := liens.size() / points.size()
		var poses := PackedVector3Array()
		for i in points.size():
			var place := Vector3.ZERO
			for j in range(i * par_point, (i + 1) * par_point):
				if poids[j] > 0.0:
					place += os[liens[j]] * points[i] * poids[j]
			poses.append(place)
		for rang: int in listes[Mesh.ARRAY_INDEX]:
			faces.append(poses[rang])
	var triangles := TriangleMesh.new()
	triangles.create_from_faces(faces)
	return triangles


# Une grille de balles sur toute sa silhouette, contre sa vraie peau.
func _comparer(ennemi: Node3D, bornes: Vector2, depart: Vector3) -> void:
	var peaux: Array = []
	for maille: MeshInstance3D in ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false):
		if not maille.is_visible_in_tree() or maille.mesh == null or _soldat.corps_vise._attache(maille, ennemi.modele_racine) != null \
				or _soldat.corps_vise._est_un_effet(maille):
			continue
		if maille.skin != null and _soldat.corps_vise._a_des_os(maille.mesh):
			var squelette := maille.get_node(maille.skeleton) as Skeleton3D
			peaux.append([squelette.global_transform.affine_inverse(), _peau_posee(maille, squelette)])
		else:
			peaux.append([maille.global_transform.affine_inverse(), maille.mesh.generate_triangle_mesh()])
	var vus := 0
	var par_corps := 0
	var par_capsule := 0
	var bas_vus := 0
	var bas_touches := 0
	var en_trop := 0
	var hors := 0
	var grand := bornes.y - bornes.x
	for i in 21:
		for j in 41:
			var but := ICI + Vector3((i / 20.0 - 0.5) * grand * 1.2, bornes.x + grand * (j + 0.5) / 41.0, 0.0)
			var sens := (but - depart).normalized()
			var vu := false
			for peau: Array in peaux:
				if peau[1] != null and not peau[1].intersect_ray(peau[0] * depart, (peau[0].basis * sens).normalized()).is_empty():
					vu = true
					break
			var touche: bool = _balle(depart, but)["ennemi"] == ennemi
			if vu:
				vus += 1
				par_corps += int(touche)
				par_capsule += int(_capsule(depart, but, ennemi))
				if j < 8:
					bas_vus += 1
					bas_touches += int(touche)
			else:
				hors += 1
				en_trop += int(touche)
	print("        %d points de peau vus : %d touchés, %d avec la capsule seule ; %d touchés à côté de la peau sur %d" % [vus, par_corps, par_capsule, en_trop, hors])
	_verifier(vus > 40 and par_corps >= vus * 0.93, "ce qui se voit se touche : %d %%" % (100 * par_corps / maxi(vus, 1)))
	_verifier(bas_vus > 0 and bas_touches >= bas_vus * 0.9, "les jambes et les pieds aussi : %d sur %d" % [bas_touches, bas_vus])


# Une vraie balle à la tête, puis une au corps : la marque à l'écran, les dégâts.
func _tester_la_marque() -> void:
	print("-- La marque --")
	var ennemi := await _poser("ennemi", "squelette_guerrier")
	var tirs: Array = []
	_soldat.tire.connect(func(_a: Vector3, _n: Vector3, touche: Node3D, tete: bool) -> void: tirs.append([touche, tete]))
	var ecran: Control = _soldat._interface
	var depart := ICI + Vector3(0.0, 1.0, LOIN)
	_soldat._envoyer(depart, (Vector3(_soldat.corps_vise.tete(ennemi)) - depart).normalized(), false)
	_verifier(tirs.size() == 1 and tirs[0] == [ennemi, true] and ecran._tete and ecran._touche > 0.3, "à la tête : la grande marque rouge")
	_soldat._envoyer(depart, (ICI + Vector3.UP * 0.9 - depart).normalized(), false)
	_verifier(tirs.size() == 2 and tirs[1] == [ennemi, false] and ecran._tete, "la balle suivante, au corps, ne l'efface pas aussitôt")
	ecran._touche = 0.0
	_soldat._envoyer(depart, (ICI + Vector3.UP * 0.9 - depart).normalized(), false)
	_verifier(not ecran._tete and ecran._touche > 0.0, "au corps : la petite croix blanche")
	ennemi.free()
