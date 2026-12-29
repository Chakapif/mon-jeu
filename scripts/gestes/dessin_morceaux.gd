extends Node3D
## =============================================================================
## dessin_morceaux.gd — Ce qu'on voit d'une dalle en morceaux (dalle_en_morceaux.gd)
## =============================================================================
## Une dalle a 1 200 morceaux, et presque tous leurs côtés sont collés à un voisin : dessinés
## quand même, ils coûtaient 3 ms par image. On ne dessine donc que :
##   - les dessus, faits une fois ;
##   - les dessous, faits une fois, montrés quand la caméra passe sous la dalle ;
##   - les tranches qu'on peut voir : au bord du vide, autour d'un morceau annoncé, et tout
##     le tour d'un morceau qui tombe. refaire() en refait la liste quand le sol change.
## La carte graphique place chaque morceau (morceaux.gdshaderinc) : UV2.x est son numéro, UV2.y
## la distance à son bord.

const VIDE := -1

var _dalle: Node3D
var _dessus := MeshInstance3D.new()
var _dessous := MeshInstance3D.new()
var _tranches := MeshInstance3D.new()
# Par morceau : le voisin (ou VIDE) -> [les points du côté qu'il touche, leurs directions].
var _cotes: Array[Dictionary] = []
var _fonds: Array[PackedVector3Array] = []
var _pres_du_vide := {}      # les morceaux dont un côté peut se voir
var _tombent := {}
var _tout := false
var _a_refaire := true
var _tache := -1
var _hauts := [PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]   # points, UV2, triangles
var _bas := [PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]


func _init(dalle: Node3D) -> void:
	_dalle = dalle
	name = "Pierre"
	for maille: MeshInstance3D in [_dessus, _dessous, _tranches]:
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(maille)
	_dessus.name = "Dessus"
	_dessous.name = "Dessous"
	_tranches.name = "Tranches"
	_tranches.mesh = ArrayMesh.new()


## Une fois tous les morceaux connus. [param boite] : la carte graphique déplace les morceaux,
## le dessin déborde de son maillage. Le travail se fait à côté : le combat se prépare pendant
## ce temps, et la pierre se voit dès qu'il est fini.
func tailler(boite: AABB) -> void:
	for maille: MeshInstance3D in [_dessus, _dessous, _tranches]:
		maille.custom_aabb = boite
	_tache = WorkerThreadPool.add_task(_tout_tailler, true, "dessin d'une dalle en morceaux")


func _tout_tailler() -> void:
	var roche := FastNoiseLite.new()
	roche.seed = _dalle.combien()
	roche.frequency = 0.22
	for i: int in _dalle.combien():
		_tailler_un(i, roche, _hauts, _bas)


func _finir() -> void:
	if _tache < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	_dessus.mesh = _maillage(_hauts, Vector3.UP)
	_dessous.mesh = _maillage(_bas, Vector3.DOWN)
	_hauts.clear()
	_bas.clear()


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PREDELETE and _tache >= 0:  # la tâche lit la dalle : elle ne doit pas lui survivre
		WorkerThreadPool.wait_for_task_completion(_tache)


# Le dessous est de la roche arrachée, en pointes ; on ne le touche pas, la collision reste
# une plaque.
func _tailler_un(i: int, roche: FastNoiseLite, hauts: Array, bas: Array) -> void:
	var tour: PackedVector3Array = _dalle._tours[i]
	var milieu: Vector3 = _dalle._milieux[i]
	var en_face: PackedInt32Array = _dalle._en_face[i]
	var n := tour.size()
	var direct: bool = _dalle._sens(tour) > 0.0
	var creux := PackedVector3Array()
	for point in tour:
		creux.append(_au_fond(roche, point, 1.0))
	var pointe := _au_fond(roche, milieu, 1.9)
	var pres := INF
	for j in n:
		pres = minf(pres, milieu.distance_to(Geometry3D.get_closest_point_to_segment(milieu, tour[j], tour[(j + 1) % n])))
	for face: Array in [[hauts, milieu, tour, direct], [bas, pointe, creux, not direct]]:
		var ici: int = face[0][0].size()
		face[0][0].append(face[1])
		face[0][0].append_array(face[2])
		face[0][1].append(Vector2(i, pres))
		for j in n:
			face[0][1].append(Vector2(i, 0.0))
			var a := ici + 1 + j
			var b := ici + 1 + (j + 1) % n
			# Les faces de Godot tournent dans le sens des aiguilles d'une montre.
			face[0][2].append_array([ici, b, a] if face[3] else [ici, a, b])
	var fond := PackedVector3Array()
	var cotes := {}
	for j in n:
		var k := (j + 1) % n
		fond.append_array([pointe, creux[j], creux[k]] if direct else [pointe, creux[k], creux[j]])
		if not cotes.has(en_face[j]):
			cotes[en_face[j]] = [PackedVector3Array(), PackedVector3Array()]
		var cote: Array = cotes[en_face[j]]
		cote[0].append_array([tour[j], tour[k], creux[j], tour[k], creux[k], creux[j]] if direct
			else [tour[j], creux[j], tour[k], tour[k], creux[j], creux[k]])
		var dehors: Vector3 = _dalle._vers_dehors(tour[j], tour[k], milieu)
		cote[1].append_array([dehors, dehors, dehors, dehors, dehors, dehors])
	_fonds.append(fond)
	_cotes.append(cotes)
	if cotes.has(VIDE):
		_pres_du_vide[i] = true


# Le bas de la roche sous ce point : le même pour deux voisins, donc aucune fente entre eux.
func _au_fond(roche: FastNoiseLite, point: Vector3, pointe: float) -> Vector3:
	var gros := 0.5 + 0.5 * roche.get_noise_2d(point.x, point.z)
	var fin := 0.5 + 0.5 * roche.get_noise_2d(point.x * 7.0 + 90.0, point.z * 7.0)
	return point + Vector3.DOWN * _dalle.epaisseur * (0.35 + 1.1 * gros + 0.6 * fin) * pointe


static func _maillage(quoi: Array, vers: Vector3) -> ArrayMesh:
	var normales := PackedVector3Array()
	normales.resize(quoi[0].size())
	normales.fill(vers)
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = quoi[0]
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV2] = quoi[1]
	tableaux[Mesh.ARRAY_INDEX] = quoi[2]
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	return maillage


func habiller(matiere: Material) -> void:
	for maille: MeshInstance3D in [_dessus, _dessous, _tranches]:
		maille.material_override = matiere


## Combien de points la carte graphique place à chaque image, la caméra au-dessus.
func sommets() -> int:
	_finir()
	return _dessus.mesh.surface_get_array_len(0) + (_tranches.mesh.surface_get_array_len(0) if _tranches.mesh.get_surface_count() > 0 else 0)


# --- Ce qui change -----------------------------------------------------------------------

## Ces morceaux tombent, ou se cachent : on verra la tranche de leurs voisins.
func ouvrir(numeros: PackedInt32Array, tombent: bool) -> void:
	_finir()
	for i in numeros:
		if tombent:
			_tombent[i] = true
		for voisin: int in _cotes[i]:
			if voisin != VIDE:
				_pres_du_vide[voisin] = true
	_a_refaire = true


## La liste des tranches à voir n'est plus la bonne.
func changer() -> void:
	_a_refaire = true


## Plus rien ne tombe.
func fin_des_chutes() -> void:
	if not _tombent.is_empty():
		_tombent.clear()
		_a_refaire = true


## Tout va s'envoler : chaque morceau se verra de tous les côtés.
func tout_ouvrir() -> void:
	_tout = true
	_a_refaire = true


func _process(_delta: float) -> void:
	if _tache >= 0:
		if not WorkerThreadPool.is_task_completed(_tache):
			return
		_finir()
	if _a_refaire:
		_a_refaire = false
		_refaire()
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var haut: float = _dalle.to_local(camera.global_position).y
		_dessus.visible = haut > -1.0 or not _tombent.is_empty() or _tout
		_dessous.visible = haut < 1.0


func _refaire() -> void:
	var points := PackedVector3Array()
	var normales := PackedVector3Array()
	var qui := PackedVector2Array()
	var entiers := {}
	entiers.merge(_tombent)
	entiers.merge(_dalle._allumes)
	if _tout:
		for i: int in _dalle.combien():
			entiers[i] = true
	for i: int in entiers:
		var fond := _fonds[i]
		points.append_array(fond)
		_noter(normales, qui, i, fond.size())
		for voisin: int in _cotes[i]:
			var cote: Array = _cotes[i][voisin]
			points.append_array(cote[0])
			normales.append_array(cote[1])
			_noter(null, qui, i, cote[0].size())
	var bords := _pres_du_vide.duplicate()
	for i: int in _dalle._allumes:
		for voisin: int in _cotes[i]:
			bords[voisin] = true
	for i: int in bords:
		if i == VIDE or entiers.has(i) or not _se_voit(i):
			continue
		for voisin: int in _cotes[i]:
			if voisin == VIDE or not _se_voit(voisin) or _dalle._allumes.has(voisin):
				var cote: Array = _cotes[i][voisin]
				points.append_array(cote[0])
				normales.append_array(cote[1])
				_noter(null, qui, i, cote[0].size())
	var maillage: ArrayMesh = _tranches.mesh
	maillage.clear_surfaces()
	if points.is_empty():
		return
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = points
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV2] = qui
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)


func _se_voit(i: int) -> bool:
	return _dalle._debout[i] == 1 and not _dalle._cachees.has(_dalle.cle(i))


# Pour ces points de plus, leur morceau ; et leur direction, vers le bas, si on la demande.
static func _noter(normales: Variant, qui: PackedVector2Array, i: int, combien: int) -> void:
	var siens := PackedVector2Array()
	siens.resize(combien)
	siens.fill(Vector2(i, 0.0))
	qui.append_array(siens)
	if normales != null:
		var vers := PackedVector3Array()
		vers.resize(combien)
		vers.fill(Vector3.DOWN)
		normales.append_array(vers)
